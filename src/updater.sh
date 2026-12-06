#!/bin/bash
# Updater – führt die Befehle aus ~/Updater/updates.conf aus.
#   updater.sh              Auswahl-Dialog (wie Updater.app)
#   updater.sh --all        alle Einträge ausführen (wöchentlicher Lauf)
#   updater.sh --list       Einträge im Terminal anzeigen
#   updater.sh --run 1,3    nur die Einträge 1 und 3 ausführen

export PATH="/opt/homebrew/bin:/opt/homebrew/sbin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"
export SUDO_ASKPASS="$HOME/Updater/askpass.sh"   # Homebrew nutzt dann "sudo -A" mit Passwort-Dialog
export HOMEBREW_NO_ENV_HINTS=1

UPD_DIR="$HOME/Updater"
CONF="$UPD_DIR/updates.conf"
LOG="$HOME/Library/Logs/Updater.log"
LOCK="$UPD_DIR/.lock"

PRODUCTS=(); DESCS=(); CMDS=()

trim() { local s="$1"; s="${s#"${s%%[![:space:]]*}"}"; s="${s%"${s##*[![:space:]]}"}"; printf '%s' "$s"; }
log()  { printf '%s  %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$*" >> "$LOG"; }
osa()  { osascript "$@" 2>/dev/null; }
notify() {
  [ -n "$UPDATER_FROM_GUI" ] && return 0     # Oberfläche zeigt den Fortschritt selbst
  osa -e 'on run argv' \
      -e 'display notification (item 2 of argv) with title "Updater" subtitle (item 1 of argv)' \
      -e 'end run' "$1" "$2" >/dev/null
}
show_log() { open -a Console "$LOG" 2>/dev/null || open -e "$LOG"; }

load_conf() {
  if [ ! -f "$CONF" ]; then
    echo "Update-Liste fehlt: $CONF" >&2
    notify "Fehler" "Update-Liste fehlt: $CONF"
    exit 1
  fi
  local line p d c
  while IFS= read -r line || [ -n "$line" ]; do
    line="$(trim "$line")"
    case "$line" in ''|\#*) continue ;; esac
    IFS='|' read -r p d c <<< "$line"      # alles nach dem 2. | ist der Befehl
    c="$(trim "$c")"
    [ -z "$c" ] && continue
    PRODUCTS+=("$(trim "$p")"); DESCS+=("$(trim "$d")"); CMDS+=("$c")
  done < "$CONF"
}

# Führt die Einträge mit den übergebenen Indizes (ab 0) aus.
run_entries() {
  # Hängengebliebene Sperre (älter als 6 Std.) entfernen
  [ -d "$LOCK" ] && find "$LOCK" -maxdepth 0 -mmin +360 -exec rmdir {} \; 2>/dev/null
  if ! mkdir "$LOCK" 2>/dev/null; then
    notify "Läuft bereits" "Es läuft gerade schon ein Update-Vorgang."
    return 2
  fi
  trap 'rmdir "$LOCK" 2>/dev/null' EXIT

  OK=0; FAIL=0; FAILED=""
  local i rc
  log "===== Start ($RUN_MODE) ====="
  for i in "$@"; do
    log "--- ${PRODUCTS[$i]}: ${DESCS[$i]}"
    log "\$ ${CMDS[$i]}"
    notify "${PRODUCTS[$i]}" "Läuft: ${DESCS[$i]}"
    echo "▶ ${PRODUCTS[$i]} – ${DESCS[$i]}"
    UPDATER_CURRENT="${PRODUCTS[$i]}" /bin/bash -o pipefail -c "${CMDS[$i]}" </dev/null >>"$LOG" 2>&1
    rc=$?
    if [ $rc -eq 0 ]; then
      OK=$((OK+1)); log "OK"; echo "  ✓ fertig"
    else
      FAIL=$((FAIL+1)); log "FEHLER (Code $rc)"; echo "  ✗ Fehler (Code $rc)"
      FAILED="$FAILED
• ${PRODUCTS[$i]} (Fehlercode $rc)"
    fi
  done
  log "===== Ende: $OK erfolgreich, $FAIL fehlgeschlagen ====="
  return 0
}

summary_text() {
  if [ "$FAIL" -eq 0 ]; then
    printf 'Alle %s Updates erfolgreich ausgeführt.' "$OK"
  else
    printf '%s erfolgreich, %s fehlgeschlagen:%s' "$OK" "$FAIL" "$FAILED"
  fi
}

# Ergebnis-Dialog mit Knopf zum Protokoll
summary_dialog() {
  local btn
  btn=$(osa -e 'on run argv' -e 'activate' \
    -e 'button returned of (display dialog (item 1 of argv) with title "Updater" buttons {"Protokoll anzeigen", "OK"} default button "OK")' \
    -e 'end run' "$(summary_text)")
  [ "$btn" = "Protokoll anzeigen" ] && show_log
}

all_indices() { local i; IDX=(); for i in "${!CMDS[@]}"; do IDX+=("$i"); done; }

gui() {
  load_conf
  local action items i sel n
  action=$(osa -e 'activate' -e 'button returned of (display dialog "Updates aus deiner Liste auswählen und ausführen – oder die Liste bearbeiten." with title "Updater" buttons {"Beenden", "Liste bearbeiten", "Updates auswählen …"} default button 3 cancel button 1)')
  case "$action" in
    "Liste bearbeiten") open -e "$CONF"; exit 0 ;;
    "Updates auswählen …") ;;
    *) exit 0 ;;
  esac

  if [ ${#CMDS[@]} -eq 0 ]; then
    osa -e 'display dialog "Die Update-Liste ist leer." with title "Updater" buttons {"OK"}' >/dev/null
    exit 0
  fi

  items=()
  for i in "${!CMDS[@]}"; do
    items+=("$((i+1)). ${PRODUCTS[$i]}  –  ${DESCS[$i]}     [ ${CMDS[$i]} ]")
  done
  sel=$(osa -e 'on run argv' -e 'activate' \
    -e 'set r to choose from list argv with title "Updater" with prompt "Welche Updates sollen ausgeführt werden?  (⌘-Klick: mehrere auswählen)" default items argv OK button name "Ausführen" cancel button name "Abbrechen" with multiple selections allowed' \
    -e 'if r is false then return ""' \
    -e 'set out to ""' \
    -e 'repeat with c in r' -e 'set out to out & (word 1 of (c as text)) & linefeed' -e 'end repeat' \
    -e 'return out' -e 'end run' "${items[@]}")
  [ -z "$sel" ] && exit 0

  IDX=()
  for n in $sel; do IDX+=("$((n-1))"); done
  RUN_MODE="manuell"
  run_entries "${IDX[@]}" || exit 0
  summary_dialog
}

case "${1:-}" in
  --all)
    load_conf; all_indices; RUN_MODE="wöchentlich"
    run_entries "${IDX[@]}" || exit 0
    if [ "$FAIL" -eq 0 ]; then notify "Wöchentliche Updates" "$(summary_text)"; else summary_dialog; fi
    ;;
  --list)
    load_conf
    printf '%-4s %-22s %-48s %s\n' "Nr." "Produkt" "Was es macht" "Befehl"
    for i in "${!CMDS[@]}"; do
      printf '%-4s %-22s %-48s %s\n' "$((i+1))" "${PRODUCTS[$i]}" "${DESCS[$i]}" "${CMDS[$i]}"
    done
    ;;
  --run)
    load_conf; IDX=(); RUN_MODE="manuell"
    for n in $(echo "$2" | tr ',' ' '); do IDX+=("$((n-1))"); done
    run_entries "${IDX[@]}" || exit 1
    echo; summary_text; echo; echo "Protokoll: $LOG"
    ;;
  ""|--gui) gui ;;
  *) sed -n '2,6p' "$0"; exit 1 ;;
esac
