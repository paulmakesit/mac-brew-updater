#!/bin/bash
# Updater – runs the commands from ~/Updater/updates.conf
#   updater.sh --all        run all active entries (weekly run)
#   updater.sh --list       show the entries in Terminal
#   updater.sh --run 1,3    run only entries 1 and 3

export PATH="/opt/homebrew/bin:/opt/homebrew/sbin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"
export SUDO_ASKPASS="$HOME/Updater/askpass.sh"   # Homebrew then uses "sudo -A" with a password dialog
export HOMEBREW_NO_ENV_HINTS=1

UPD_DIR="$HOME/Updater"
CONF="$UPD_DIR/updates.conf"
LOG="$HOME/Library/Logs/Updater.log"
LOCK="$UPD_DIR/.lock"
LASTRUN="$UPD_DIR/last-run.json"

# ---------------------------------------------------------------- language
UPD_LANG="$(sed -n 's/.*"lang"[[:space:]]*:[[:space:]]*"\([a-z]*\)".*/\1/p' "$UPD_DIR/settings.json" 2>/dev/null)"
case "$UPD_LANG" in de|en|fr) ;; *) UPD_LANG=en ;; esac

t() { # t <key> [args…] – translated text
  local k="$1"; shift
  case "$UPD_LANG:$k" in
    de:noconf) printf 'Update-Liste fehlt: %s' "$1" ;;
    en:noconf) printf 'Update list missing: %s' "$1" ;;
    fr:noconf) printf 'Liste de mises à jour introuvable : %s' "$1" ;;
    de:error)  printf 'Fehler' ;;           en:error)  printf 'Error' ;;              fr:error)  printf 'Erreur' ;;
    de:busy)   printf 'Es läuft gerade schon ein Update-Vorgang.' ;;
    en:busy)   printf 'An update is already running.' ;;
    fr:busy)   printf 'Une mise à jour est déjà en cours.' ;;
    de:busyt)  printf 'Läuft bereits' ;;    en:busyt)  printf 'Already running' ;;    fr:busyt)  printf 'Déjà en cours' ;;
    de:runs)   printf 'Läuft: %s' "$1" ;;   en:runs)   printf 'Running: %s' "$1" ;;   fr:runs)   printf 'En cours : %s' "$1" ;;
    de:done)   printf 'fertig' ;;           en:done)   printf 'done' ;;               fr:done)   printf 'terminé' ;;
    de:code)   printf 'Fehlercode %s' "$1" ;;
    en:code)   printf 'error code %s' "$1" ;;
    fr:code)   printf 'code d’erreur %s' "$1" ;;
    de:weekly) printf 'wöchentlich' ;;      en:weekly) printf 'weekly' ;;             fr:weekly) printf 'hebdomadaire' ;;
    de:manual) printf 'manuell' ;;          en:manual) printf 'manual' ;;             fr:manual) printf 'manuel' ;;
    de:allok)  printf 'Alle %s Updates erfolgreich ausgeführt.' "$1" ;;
    en:allok)  printf 'All %s updates completed successfully.' "$1" ;;
    fr:allok)  printf 'Les %s mises à jour ont réussi.' "$1" ;;
    de:somefail) printf '%s erfolgreich, %s fehlgeschlagen:%s' "$1" "$2" "$3" ;;
    en:somefail) printf '%s succeeded, %s failed:%s' "$1" "$2" "$3" ;;
    fr:somefail) printf '%s réussies, %s en échec :%s' "$1" "$2" "$3" ;;
    de:weeklyt) printf 'Wöchentliche Updates' ;;
    en:weeklyt) printf 'Weekly updates' ;;
    fr:weeklyt) printf 'Mises à jour hebdomadaires' ;;
    de:showlog) printf 'Protokoll anzeigen' ;;
    en:showlog) printf 'Show log' ;;
    fr:showlog) printf 'Afficher le journal' ;;
    de:hdr)    printf '%-4s %-22s %-48s %s' "Nr." "Produkt" "Was es macht" "Befehl" ;;
    en:hdr)    printf '%-4s %-22s %-48s %s' "No." "Product" "What it does" "Command" ;;
    fr:hdr)    printf '%-4s %-22s %-48s %s' "N°" "Produit" "Ce que ça fait" "Commande" ;;
    de:logfile) printf 'Protokoll: %s' "$1" ;;
    en:logfile) printf 'Log: %s' "$1" ;;
    fr:logfile) printf 'Journal : %s' "$1" ;;
    *) printf '%s' "$k" ;;
  esac
}

PRODUCTS=(); DESCS=(); CMDS=()

trim() { local s="$1"; s="${s#"${s%%[![:space:]]*}"}"; s="${s%"${s##*[![:space:]]}"}"; printf '%s' "$s"; }
log()  { printf '%s  %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$*" >> "$LOG"; }
osa()  { osascript "$@" 2>/dev/null; }
notify() {
  [ -n "$UPDATER_FROM_GUI" ] && return 0     # the app window shows progress itself
  osa -e 'on run argv' \
      -e 'display notification (item 2 of argv) with title "Updater" subtitle (item 1 of argv)' \
      -e 'end run' "$1" "$2" >/dev/null
}
show_log() { open -a Console "$LOG" 2>/dev/null || open -e "$LOG"; }

load_conf() {
  if [ ! -f "$CONF" ]; then
    t noconf "$CONF" >&2; echo >&2
    notify "$(t error)" "$(t noconf "$CONF")"
    exit 1
  fi
  local line p d c
  while IFS= read -r line || [ -n "$line" ]; do
    line="$(trim "$line")"
    case "$line" in ''|\#*) continue ;; esac
    IFS='|' read -r p d c <<< "$line"      # everything after the 2nd | is the command
    c="$(trim "$c")"
    [ -z "$c" ] && continue
    PRODUCTS+=("$(trim "$p")"); DESCS+=("$(trim "$d")"); CMDS+=("$c")
  done < "$CONF"
}

# Runs the entries with the given indices (starting at 0).
run_entries() {
  # remove a stale lock (older than 6 hours)
  [ -d "$LOCK" ] && find "$LOCK" -maxdepth 0 -mmin +360 -exec rmdir {} \; 2>/dev/null
  if ! mkdir "$LOCK" 2>/dev/null; then
    notify "$(t busyt)" "$(t busy)"
    return 2
  fi
  trap 'rmdir "$LOCK" 2>/dev/null' EXIT

  OK=0; FAIL=0; FAILED=""
  local i rc
  log "===== Start ($RUN_MODE) ====="
  for i in "$@"; do
    log "--- ${PRODUCTS[$i]}: ${DESCS[$i]}"
    log "\$ ${CMDS[$i]}"
    notify "${PRODUCTS[$i]}" "$(t runs "${DESCS[$i]}")"
    echo "▶ ${PRODUCTS[$i]} – ${DESCS[$i]}"
    UPDATER_CURRENT="${PRODUCTS[$i]}" /bin/bash -o pipefail -c "${CMDS[$i]}" </dev/null >>"$LOG" 2>&1
    rc=$?
    if [ $rc -eq 0 ]; then
      OK=$((OK+1)); log "OK"; echo "  ✓ $(t done)"
    else
      FAIL=$((FAIL+1)); log "$(t error) ($rc)"; echo "  ✗ $(t error) ($rc)"
      FAILED="$FAILED
• ${PRODUCTS[$i]} ($(t code $rc))"
    fi
  done
  log "===== End: OK=$OK, FAILED=$FAIL ====="
  printf '{"time": "%s", "ok": %d, "fail": %d}\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$OK" "$FAIL" > "$LASTRUN"
  return 0
}

summary_text() {
  if [ "$FAIL" -eq 0 ]; then t allok "$OK"; else t somefail "$OK" "$FAIL" "$FAILED"; fi
}

# result dialog with a button to open the log
summary_dialog() {
  local btn
  btn=$(osa -e 'on run argv' -e 'activate' \
    -e 'button returned of (display dialog (item 1 of argv) with title "Updater" buttons {(item 2 of argv), "OK"} default button "OK")' \
    -e 'end run' "$(summary_text)" "$(t showlog)")
  [ "$btn" = "$(t showlog)" ] && show_log
}

all_indices() { local i; IDX=(); for i in "${!CMDS[@]}"; do IDX+=("$i"); done; }

case "${1:-}" in
  --all)
    load_conf; all_indices; RUN_MODE="$(t weekly)"
    run_entries "${IDX[@]}" || exit 0
    if [ "$FAIL" -eq 0 ]; then notify "$(t weeklyt)" "$(summary_text)"; else summary_dialog; fi
    ;;
  --list)
    load_conf
    t hdr; echo
    for i in "${!CMDS[@]}"; do
      printf '%-4s %-22s %-48s %s\n' "$((i+1))" "${PRODUCTS[$i]}" "${DESCS[$i]}" "${CMDS[$i]}"
    done
    ;;
  --run)
    load_conf; IDX=(); RUN_MODE="$(t manual)"
    for n in $(echo "$2" | tr ',' ' '); do IDX+=("$((n-1))"); done
    run_entries "${IDX[@]}" || exit 1
    echo; summary_text; echo; t logfile "$LOG"; echo
    ;;
  *) sed -n '2,5p' "$0"; exit 1 ;;
esac
