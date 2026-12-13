#!/bin/bash
# =============================================================================
#  Updater for macOS – installer
#  https://github.com/paulmakesit/mac-brew-updater
#
#  Installs or updates (only inside your home folder, no sudo needed):
#    ~/Updater/updates.conf          your update list (kept when reinstalling)
#    ~/Updater/updater.sh            runs the list (also used by the weekly run)
#    ~/Updater/askpass.sh            password dialog if an update needs admin rights
#    ~/Updater/adopt.sh              hands existing apps over to Homebrew
#    ~/Updater/gui/                  the app window (local web page + small Python server)
#    ~/Applications/Updater.app      opens the window
#    ~/Desktop/Updater               shortcut on the desktop
#    ~/Library/LaunchAgents/de.local.updater.plist      weekly automatic run
#    ~/Library/LaunchAgents/de.local.updater.gui.plist  background service for the window
#
#  Usage:
#    bash install.sh                 install / update
#    bash install.sh --lang de|en|fr install with a specific language
#    bash install.sh --uninstall     remove again (your list is kept)
# =============================================================================
set -e

UPD_DIR="$HOME/Updater"
APP="$HOME/Applications/Updater.app"
LINK="$HOME/Desktop/Updater"
LABEL="de.local.updater"
PLIST="$HOME/Library/LaunchAgents/$LABEL.plist"
GUI_LABEL="de.local.updater.gui"
GUI_PLIST="$HOME/Library/LaunchAgents/$GUI_LABEL.plist"

# ---------------------------------------------------------------- language
ACTION="install"; UPD_LANG=""
while [ $# -gt 0 ]; do
  case "$1" in
    --uninstall) ACTION="uninstall" ;;
    --lang) UPD_LANG="$2"; shift ;;
    --lang=*) UPD_LANG="${1#--lang=}" ;;
  esac
  shift
done
if [ -z "$UPD_LANG" ] && [ -f "$UPD_DIR/settings.json" ]; then   # keep the language chosen earlier
  UPD_LANG="$(sed -n 's/.*"lang"[[:space:]]*:[[:space:]]*"\([a-z]*\)".*/\1/p' "$UPD_DIR/settings.json")"
fi
if [ -z "$UPD_LANG" ]; then                                      # otherwise: language of the Mac
  UPD_LANG="$(defaults read -g AppleLanguages 2>/dev/null | sed -n '2s/[^a-zA-Z]*\([a-z][a-z]\).*/\1/p')"
fi
case "$UPD_LANG" in de|en|fr) ;; *) UPD_LANG=en ;; esac

m() { # m <key> [arg] – installer messages
  case "$UPD_LANG:$1" in
    de:notmac)   echo "Dieses Skript ist für macOS gedacht." ;;
    en:notmac)   echo "This script is meant for macOS." ;;
    fr:notmac)   echo "Ce script est destiné à macOS." ;;
    de:removed)  echo "Updater entfernt." ;;
    en:removed)  echo "Updater removed." ;;
    fr:removed)  echo "Updater supprimé." ;;
    de:kept)     echo "Deine Liste liegt weiterhin unter $2 (bei Bedarf selbst löschen)." ;;
    en:kept)     echo "Your list is still at $2 (delete it yourself if you like)." ;;
    fr:kept)     echo "Votre liste reste dans $2 (supprimez-la vous-même si besoin)." ;;
    de:nopy)     echo "Python 3 wurde nicht gefunden. Bitte zuerst ausführen:  xcode-select --install" ;;
    en:nopy)     echo "Python 3 was not found. Please run first:  xcode-select --install" ;;
    fr:nopy)     echo "Python 3 est introuvable. Veuillez d’abord exécuter :  xcode-select --install" ;;
    de:newlist)  echo "Neue Update-Liste angelegt: $2" ;;
    en:newlist)  echo "New update list created: $2" ;;
    fr:newlist)  echo "Nouvelle liste de mises à jour créée : $2" ;;
    de:tip)      echo "Tipp: Im Fenster unter „Programme zu Homebrew überführen“ deine Apps hinzufügen." ;;
    en:tip)      echo "Tip: add your apps in the window under “Move apps to Homebrew”." ;;
    fr:tip)      echo "Astuce : ajoutez vos applications dans la fenêtre sous « Transférer des applications vers Homebrew »." ;;
    de:keeplist) echo "Deine Update-Liste bleibt erhalten: $2" ;;
    en:keeplist) echo "Your update list is kept: $2" ;;
    fr:keeplist) echo "Votre liste de mises à jour est conservée : $2" ;;
    de:noicon)   echo "Hinweis: App-Symbol konnte nicht erzeugt werden (die App funktioniert trotzdem)." ;;
    en:noicon)   echo "Note: the app icon could not be created (the app works anyway)." ;;
    fr:noicon)   echo "Remarque : l’icône n’a pas pu être créée (l’application fonctionne quand même)." ;;
    de:app)      echo "App installiert: $2" ;;
    en:app)      echo "App installed: $2" ;;
    fr:app)      echo "Application installée : $2" ;;
    de:link)     echo "Verknüpfung auf dem Schreibtisch: Updater" ;;
    en:link)     echo "Desktop shortcut: Updater" ;;
    fr:link)     echo "Raccourci sur le bureau : Updater" ;;
    de:service)  echo "Hintergrunddienst des Fensters gestartet." ;;
    en:service)  echo "Background service for the window started." ;;
    fr:service)  echo "Service d’arrière-plan de la fenêtre démarré." ;;
    de:done)     echo "Fertig. Doppelklick auf „Updater“ auf dem Schreibtisch öffnet das Fenster." ;;
    en:done)     echo "Done. Double-click “Updater” on your desktop to open the window." ;;
    fr:done)     echo "Terminé. Double-cliquez sur « Updater » sur le bureau pour ouvrir la fenêtre." ;;
  esac
}

if [ "$(uname -s)" != "Darwin" ]; then
  m notmac >&2
  exit 1
fi

# stop a running window service (if any)
stop_gui() {
  launchctl bootout "gui/$(id -u)/$GUI_LABEL" 2>/dev/null || true
  if [ -f "$UPD_DIR/.gui" ]; then
    read -r port token < "$UPD_DIR/.gui" || true
    curl -s -m 3 -X POST -H "X-Token: $token" -H "Content-Type: application/json" -d '{}' \
      "http://127.0.0.1:$port/api/quit" >/dev/null 2>&1 || true
    rm -f "$UPD_DIR/.gui"
  fi
}

# ---------------------------------------------------------------- uninstall
if [ "$ACTION" = "uninstall" ]; then
  stop_gui
  launchctl bootout "gui/$(id -u)/$LABEL" 2>/dev/null || true
  rm -f  "$PLIST" "$GUI_PLIST" "$LINK" "$UPD_DIR/schedule.json" "$UPD_DIR/.gui-token"
  rm -f  "$UPD_DIR/settings.json" "$UPD_DIR/last-run.json" "$UPD_DIR/ignore.json"
  rm -rf "$APP" "$UPD_DIR/gui"
  rm -f  "$UPD_DIR/updater.sh" "$UPD_DIR/askpass.sh" "$UPD_DIR/adopt.sh"
  m removed
  m kept "$UPD_DIR/updates.conf"
  exit 0
fi

# find Python 3 (comes with the Command Line Tools that Homebrew requires)
PY=""
for c in /usr/bin/python3 /opt/homebrew/bin/python3 /usr/local/bin/python3; do
  if [ -x "$c" ] && "$c" -c 'import http.server, plistlib' >/dev/null 2>&1; then PY="$c"; break; fi
done
if [ -z "$PY" ]; then
  m nopy >&2
  exit 1
fi

stop_gui
mkdir -p "$UPD_DIR/gui" "$HOME/Applications" "$HOME/Library/LaunchAgents" "$HOME/Library/Logs"

# ---------------------------------------------------------------- update list
if [ ! -f "$UPD_DIR/updates.conf" ]; then
  case "$UPD_LANG" in
    de) H1="Updater – deine Update-Liste (auch über das Fenster bearbeitbar)"
        H2="Format pro Zeile:   Produkt | Was es macht | Befehl"
        H3="Zeilen, die mit # beginnen, sind deaktiviert."
        E1="Homebrew            | Paketlisten von Homebrew aktualisieren    | brew update"
        E2="Homebrew-Programme  | Alle Kommandozeilen-Programme             | brew upgrade --formula"
        E4="Homebrew-Apps       | Alle übrigen Homebrew-Apps                | brew upgrade --cask"
        E3="Homebrew            | Alte Versionen und Downloads aufräumen    | brew cleanup" ;;
    fr) H1="Updater – votre liste de mises à jour (modifiable aussi dans la fenêtre)"
        H2="Format par ligne :   Produit | Ce que ça fait | Commande"
        H3="Les lignes commençant par # sont désactivées."
        E1="Homebrew            | Mettre à jour les listes de Homebrew      | brew update"
        E2="Outils Homebrew     | Tous les outils en ligne de commande      | brew upgrade --formula"
        E4="Applications Homebrew | Toutes les autres applications Homebrew | brew upgrade --cask"
        E3="Homebrew            | Supprimer anciennes versions et fichiers  | brew cleanup" ;;
    *)  H1="Updater – your update list (can also be edited in the window)"
        H2="Format per line:   Product | What it does | Command"
        H3="Lines starting with # are disabled."
        E1="Homebrew            | Update Homebrew package lists             | brew update"
        E2="Homebrew tools      | All command-line tools                    | brew upgrade --formula"
        E4="Homebrew apps       | All other Homebrew apps                   | brew upgrade --cask"
        E3="Homebrew            | Remove old versions and downloads         | brew cleanup" ;;
  esac
  printf '# %s\n#  %s\n#  %s\n#  %s\n# %s\n\n%s\n%s\n%s\n%s\n' \
    "=====================================================================" "$H1" "$H2" "$H3" \
    "=====================================================================" "$E1" "$E2" "$E4" "$E3" > "$UPD_DIR/updates.conf"
  m newlist "$UPD_DIR/updates.conf"
  m tip
else
  m keeplist "$UPD_DIR/updates.conf"
fi

# ---------------------------------------------------------------- program files
cat > "$UPD_DIR/updater.sh" <<'__UPDATER_SH__'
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
__UPDATER_SH__
cat > "$UPD_DIR/askpass.sh" <<'__ASKPASS_SH__'
#!/bin/bash
# Called by sudo when an update needs administrator rights.
L="$(sed -n 's/.*"lang"[[:space:]]*:[[:space:]]*"\([a-z]*\)".*/\1/p' "$HOME/Updater/settings.json" 2>/dev/null)"
APP="${UPDATER_CURRENT:-Update}"
case "$L" in
  de) MSG="„$APP“ braucht Administratorrechte.

Bitte gib dein Mac-Passwort ein:"; OK="OK"; CANCEL="Abbrechen" ;;
  fr) MSG="« $APP » a besoin des droits d’administrateur.

Veuillez saisir le mot de passe de votre Mac :"; OK="OK"; CANCEL="Annuler" ;;
  *)  MSG="“$APP” needs administrator rights.

Please enter your Mac password:"; OK="OK"; CANCEL="Cancel" ;;
esac
osascript -e 'on run argv' -e 'activate' \
  -e 'text returned of (display dialog (item 1 of argv) with title "Updater" default answer "" with hidden answer with icon caution buttons {(item 3 of argv), (item 2 of argv)} default button (item 2 of argv) cancel button (item 3 of argv))' \
  -e 'end run' "$MSG" "$OK" "$CANCEL"
__ASKPASS_SH__
cat > "$UPD_DIR/adopt.sh" <<'__ADOPT_SH__'
#!/bin/bash
# Hands installed apps over to Homebrew (called by the Updater window).
#   adopt.sh "<cask>:<force 0|1>:<App name.app>" …
# Output per app:  ▶ <cask>   then   ✓ <cask> <CODE>   or   ✗ <cask> <CODE>
# Codes (translated by the window): ADOPTED ALREADY FORCED RUNNING FORCEFAIL DIFFERS

export PATH="/opt/homebrew/bin:/opt/homebrew/sbin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"
export SUDO_ASKPASS="$HOME/Updater/askpass.sh"
export HOMEBREW_NO_ENV_HINTS=1 HOMEBREW_NO_AUTO_UPDATE=1
LOG="$HOME/Library/Logs/Updater.log"
log() { printf '%s  %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$*" >> "$LOG"; }

is_running() { # is the app running right now?
  [ -n "$1" ] || return 1
  local procs; procs="$(ps -axo command=)"
  case "$procs" in *"/$1/Contents/MacOS/"*) return 0 ;; *) return 1 ;; esac
}

log "===== Homebrew adoption ====="
for spec in "$@"; do
  token="${spec%%:*}"; rest="${spec#*:}"; force="${rest%%:*}"; app="${rest#*:}"
  echo "▶ $token"
  log "--- $token ($app)"
  if brew list --cask "$token" >/dev/null 2>&1; then
    echo "✓ $token ALREADY"; log "already managed by Homebrew"; continue
  fi
  if is_running "$app"; then
    echo "✗ $token RUNNING"; log "app is running – skipped"; continue
  fi
  if UPDATER_CURRENT="${app%.app}" brew install --cask --adopt "$token" </dev/null >>"$LOG" 2>&1; then
    echo "✓ $token ADOPTED"; log "OK (adopt)"; continue
  fi
  if [ "$force" = "1" ]; then
    if UPDATER_CURRENT="${app%.app}" brew install --cask --force "$token" </dev/null >>"$LOG" 2>&1; then
      echo "✓ $token FORCED"; log "OK (force)"
    else
      echo "✗ $token FORCEFAIL"; log "ERROR (force)"
    fi
  else
    echo "✗ $token DIFFERS"; log "ERROR (adopt: version differs)"
  fi
done
log "===== Homebrew adoption finished ====="
__ADOPT_SH__
cat > "$UPD_DIR/gui/gui.py" <<'__GUI_PY__'
#!/usr/bin/env python3
"""Updater – app window backend.

Small local web server, reachable only on 127.0.0.1 and protected by a
random token. Runs permanently as a LaunchAgent (de.local.updater.gui);
Updater.app only opens the window.
"""
import atexit
import datetime
import json
import os
import plistlib
import re
import secrets
import shutil
import subprocess
import sys
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qs, urlparse

HOME = os.path.expanduser("~")
UPD = os.path.join(HOME, "Updater")
CONF = os.path.join(UPD, "updates.conf")
RUNNER = os.path.join(UPD, "updater.sh")
ADOPTER = os.path.join(UPD, "adopt.sh")
IGNOREFILE = os.path.join(UPD, "ignore.json")
SETTINGS = os.path.join(UPD, "settings.json")
LASTRUN = os.path.join(UPD, "last-run.json")
HTML = os.path.join(UPD, "gui", "index.html")
STATEFILE = os.path.join(UPD, ".gui")
SCHED = os.path.join(UPD, "schedule.json")
LOG = os.path.join(HOME, "Library", "Logs", "Updater.log")
LAUNCHD_LOG = os.path.join(HOME, "Library", "Logs", "Updater-launchd.log")
LABEL = "de.local.updater"
PLIST = os.path.join(HOME, "Library", "LaunchAgents", LABEL + ".plist")
BASE_PORT = int(os.environ.get("UPDATER_PORT", "47811"))
TOKENFILE = os.path.join(UPD, ".gui-token")

os.environ["PATH"] = "/opt/homebrew/bin:/opt/homebrew/sbin:/usr/local/bin:" + os.environ.get("PATH", "/usr/bin:/bin:/usr/sbin:/sbin")
os.environ["HOMEBREW_NO_ENV_HINTS"] = "1"



def load_token():
    """The token survives restarts so that open windows keep working."""
    try:
        with open(TOKENFILE) as f:
            t = f.read().strip()
        if len(t) >= 20:
            return t
    except OSError:
        pass
    t = secrets.token_urlsafe(24)
    old = os.umask(0o077)
    with open(TOKENFILE, "w") as f:
        f.write(t + "\n")
    os.umask(old)
    return t


TOKEN = load_token()
PORT = BASE_PORT
LANGS = ("de", "en", "fr")
MSG = {
    "busy": {"de": "Es läuft bereits ein Vorgang.", "en": "Another task is already running.",
             "fr": "Une autre opération est déjà en cours."},
    "nosel": {"de": "Keine aktiven Einträge ausgewählt.", "en": "No active entries selected.",
              "fr": "Aucune entrée active sélectionnée."},
    "noapps": {"de": "Keine Programme ausgewählt.", "en": "No apps selected.", "fr": "Aucune application sélectionnée."},
    "locked": {"de": "Während eines Vorgangs kann die Liste nicht geändert werden.",
               "en": "The list can’t be changed while a task is running.",
               "fr": "La liste ne peut pas être modifiée pendant une opération."},
    "sched": {"de": "Zeitplan konnte nicht aktiviert werden: ", "en": "Could not activate the schedule: ",
              "fr": "Impossible d’activer la planification : "},
    "nobrew": {"de": "brew outdated lieferte keine Daten", "en": "brew outdated returned no data",
               "fr": "brew outdated n’a renvoyé aucune donnée"},
    "nocat": {"de": "Homebrew-Katalog nicht gefunden. Bitte im Terminal einmal „brew update“ ausführen.",
              "en": "Homebrew catalog not found. Please run “brew update” once in Terminal.",
              "fr": "Catalogue Homebrew introuvable. Veuillez exécuter « brew update » une fois dans le Terminal."},
    "baddata": {"de": "Ungültige Daten", "en": "Invalid data", "fr": "Données invalides"},
    "open": {"de": "Bitte den Updater über das Symbol auf dem Schreibtisch öffnen.",
             "en": "Please open Updater using the icon on your desktop.",
             "fr": "Veuillez ouvrir Updater avec l’icône sur votre bureau."},
    "header": {"de": ["Updater – deine Update-Liste (auch über die Oberfläche bearbeitbar)",
                      "Format pro Zeile:   Produkt | Was es macht | Befehl",
                      "Zeilen, die mit # beginnen, sind deaktiviert."],
               "en": ["Updater – your update list (can also be edited in the app)",
                      "Format per line:   Product | What it does | Command",
                      "Lines starting with # are disabled."],
               "fr": ["Updater – votre liste de mises à jour (modifiable aussi dans l’application)",
                      "Format par ligne :   Produit | Ce que ça fait | Commande",
                      "Les lignes commençant par # sont désactivées."]},
    "next": {"de": "Nächster automatischer Lauf: {}", "en": "Next automatic run: {}",
             "fr": "Prochaine exécution automatique : {}"},
    "catchName": {"de": "Homebrew-Apps", "en": "Homebrew apps", "fr": "Applications Homebrew"},
    "catchDesc": {"de": "Alle übrigen Homebrew-Apps", "en": "All other Homebrew apps",
                  "fr": "Toutes les autres applications Homebrew"},
    "catchAdded": {"de": "Neuer Eintrag in deiner Liste: „brew upgrade --cask“ (alle übrigen Homebrew-Apps).",
                   "en": "New entry in your list: “brew upgrade --cask” (all other Homebrew apps).",
                   "fr": "Nouvelle entrée dans votre liste : « brew upgrade --cask » (toutes les autres applications Homebrew)."},
    "off": {"de": "Automatischer Lauf ist ausgeschaltet.", "en": "Automatic run is turned off.",
            "fr": "L’exécution automatique est désactivée."},
}


def get_lang():
    try:
        with open(SETTINGS) as f:
            lang = json.load(f).get("lang")
        if lang in LANGS:
            return lang
    except Exception:
        pass
    return "en"


def load_settings():
    try:
        with open(SETTINGS) as f:
            data = json.load(f)
        return data if isinstance(data, dict) else {}
    except Exception:
        return {}


def save_settings(data):
    with open(SETTINGS, "w") as f:
        json.dump(data, f)


def set_lang(lang):
    if lang not in LANGS:
        raise ValueError(lang)
    data = load_settings()
    data["lang"] = lang
    save_settings(data)


def M(key):
    return MSG[key].get(get_lang(), MSG[key]["en"])


class UserError(RuntimeError):
    pass


# ---------------------------------------------------------------- update list
def load_entries():
    entries = []
    if not os.path.exists(CONF):
        return entries
    with open(CONF, encoding="utf-8") as f:
        for raw in f:
            line = raw.strip()
            if not line:
                continue
            disabled = line.startswith("#")
            body = line.lstrip("#").strip() if disabled else line
            parts = body.split("|", 2)
            if len(parts) < 3:
                continue
            p, d, c = (x.strip() for x in parts)
            if not p or not c:
                continue
            if disabled and (p.startswith("Format") or ":" in p or p.startswith("-")):
                continue
            entries.append({"product": p, "desc": d, "cmd": c, "enabled": not disabled})
    return entries


def _clean(s, allow_pipe=False):
    s = " ".join(str(s).split())
    return s if allow_pipe else s.replace("|", "/")


def save_entries(entries):
    lines = ["# " + "=" * 69] + ["#  " + h for h in M("header")] + ["# " + "=" * 69, ""]
    for e in entries:
        p, d, c = _clean(e.get("product", "")), _clean(e.get("desc", "")), _clean(e.get("cmd", ""), True)
        if not p or not c:
            continue
        prefix = "" if e.get("enabled", True) else "# "
        lines.append(f"{prefix}{p:<19} | {d:<41} | {c}")
    if os.path.exists(CONF):
        shutil.copy2(CONF, CONF + ".bak")
    tmp = CONF + ".tmp"
    with open(tmp, "w", encoding="utf-8") as f:
        f.write("\n".join(lines) + "\n")
    os.replace(tmp, CONF)


# ------------------------------------------------------------------- schedule
def load_schedule():
    if os.path.exists(SCHED):
        try:
            with open(SCHED) as f:
                s = json.load(f)
            return {k: s[k] for k in ("enabled", "weekday", "hour", "minute")}
        except Exception:
            pass
    s = {"enabled": os.path.exists(PLIST), "weekday": 1, "hour": 10, "minute": 0}
    if os.path.exists(PLIST):
        try:
            with open(PLIST, "rb") as f:
                ci = plistlib.load(f).get("StartCalendarInterval", {})
            s.update(weekday=int(ci.get("Weekday", 1)) % 7, hour=int(ci.get("Hour", 10)),
                     minute=int(ci.get("Minute", 0)))
        except Exception:
            pass
    return s


def next_run(s):
    """Next run as "YYYY-MM-DD HH:MM" (local time) or None."""
    if not s["enabled"]:
        return None
    now = datetime.datetime.now()
    py_wd = (s["weekday"] + 6) % 7  # launchd: 0 = So, 1 = Mo … / Python: 0 = Mo
    for d in range(0, 8):
        cand = (now + datetime.timedelta(days=d)).replace(hour=s["hour"], minute=s["minute"], second=0, microsecond=0)
        if cand.weekday() == py_wd and cand > now:
            return cand.strftime("%Y-%m-%d %H:%M")
    return None


def launchctl(*args):
    return subprocess.run(["launchctl", *args], capture_output=True, text=True)


def apply_schedule(s):
    s = {"enabled": bool(s.get("enabled")),
         "weekday": int(s.get("weekday", 1)) % 7,
         "hour": max(0, min(23, int(s.get("hour", 10)))),
         "minute": max(0, min(59, int(s.get("minute", 0))))}
    domain = f"gui/{os.getuid()}"
    launchctl("bootout", f"{domain}/{LABEL}")
    if s["enabled"]:
        os.makedirs(os.path.dirname(PLIST), exist_ok=True)
        with open(PLIST, "wb") as f:
            plistlib.dump({
                "Label": LABEL,
                "ProgramArguments": ["/bin/bash", RUNNER, "--all"],
                "StartCalendarInterval": {"Weekday": s["weekday"], "Hour": s["hour"], "Minute": s["minute"]},
                "StandardOutPath": LAUNCHD_LOG,
                "StandardErrorPath": LAUNCHD_LOG,
            }, f)
        err = ""
        for _ in range(8):  # bootout is asynchronous – retry briefly
            r = launchctl("bootstrap", domain, PLIST)
            if r.returncode == 0:
                err = ""
                break
            err = (r.stderr or r.stdout).strip()
            time.sleep(0.5)
        if err:
            raise UserError(M("sched") + err)
    elif os.path.exists(PLIST):
        os.remove(PLIST)
    with open(SCHED, "w") as f:
        json.dump(s, f)
    return s


# ----------------------------------------------------------------- update run
RUN = {"running": False, "ids": [], "status": {}, "lines": [], "rc": None,
       "started": None, "finished": None, "log_offset": 0, "message": ""}
RUN_LOCK = threading.Lock()


def start_run(ids):
    with RUN_LOCK:
        if RUN["running"] or ADOPT["running"] or DOCTOR["running"]:
            raise UserError(M("busy"))
        entries = load_entries()
        pos, mapping = 0, {}
        for i, e in enumerate(entries):
            if e["enabled"]:
                pos += 1
                mapping[i] = pos
        ids = [i for i in ids if i in mapping]
        if not ids:
            raise UserError(M("nosel"))
        try:
            offset = os.path.getsize(LOG)
        except OSError:
            offset = 0
        RUN.update(running=True, ids=ids, status={str(i): "waiting" for i in ids}, lines=[], rc=None,
                   started=time.time(), finished=None, log_offset=offset, message="")
        proc = subprocess.Popen(["/bin/bash", RUNNER, "--run", ",".join(str(mapping[i]) for i in ids)],
                                stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True,
                                env=dict(os.environ, UPDATER_FROM_GUI="1"))
    threading.Thread(target=_follow, args=(proc, ids), daemon=True).start()


def _follow(proc, ids):
    k = -1
    for line in proc.stdout:
        line = line.rstrip("\n")
        RUN["lines"].append(line)
        if line.startswith("▶"):
            k += 1
            if k < len(ids):
                RUN["status"][str(ids[k])] = "running"
        elif line.strip().startswith("✓") and 0 <= k < len(ids):
            RUN["status"][str(ids[k])] = "ok"
        elif line.strip().startswith("✗") and 0 <= k < len(ids):
            RUN["status"][str(ids[k])] = "error"
    rc = proc.wait()
    if k < 0 and rc != 0:
        RUN["message"] = "busy"
        for i in ids:
            RUN["status"][str(i)] = "skipped"
    RUN.update(running=False, rc=rc, finished=time.time())


def read_log(offset=None, tail=60000):
    try:
        size = os.path.getsize(LOG)
    except OSError:
        return ""
    start = offset if offset is not None else max(0, size - tail)
    start = max(start, size - 400000)
    with open(LOG, "rb") as f:
        f.seek(start)
        return f.read().decode("utf-8", "replace")


def last_run():
    """Result of the last run: {"time": "YYYY-MM-DD HH:MM:SS", "ok": n, "fail": n}."""
    try:
        with open(LASTRUN) as f:
            d = json.load(f)
        return {"time": d["time"], "ok": int(d["ok"]), "fail": int(d["fail"])}
    except Exception:
        pass
    # older versions: read the result from the log
    for line in reversed(read_log(tail=20000).splitlines()):
        m = re.match(r"^(\d{4}-\d\d-\d\d \d\d:\d\d:\d\d)\s+===== \w+: (\d+) \D+, (\d+) \D+=====", line)
        if m:
            return {"time": m.group(1), "ok": int(m.group(2)), "fail": int(m.group(3))}
    return None


# ----------------------------------------------------------- outdated packages
def outdated():
    r = subprocess.run(["brew", "outdated", "--json=v2"], capture_output=True, text=True, timeout=300)
    try:
        data = json.loads(r.stdout or "{}")
    except ValueError:
        raise UserError((r.stderr or M("nobrew")).strip())

    def ver(v):
        return ", ".join(v) if isinstance(v, list) else str(v or "")
    return {
        "formulae": {f["name"]: {"installed": ver(f.get("installed_versions")), "current": ver(f.get("current_version"))}
                     for f in data.get("formulae", [])},
        "casks": {c["name"]: {"installed": ver(c.get("installed_versions")), "current": ver(c.get("current_version"))}
                  for c in data.get("casks", [])},
        "checked": int(time.time()),
        "notListed": [x for x in not_listed() if x["token"] not in set(load_settings().get("nlDismissed", []))],
    }


# --------------------------------------------------- adoption into Homebrew
ADOPT = {"running": False, "keys": [], "status": {}, "msg": {}, "lines": [], "log_offset": 0,
         "started": None, "meta": {}, "added": []}


def load_ignore():
    try:
        with open(IGNOREFILE) as f:
            return set(json.load(f))
    except Exception:
        return set()


def save_ignore(tokens):
    with open(IGNOREFILE, "w") as f:
        json.dump(sorted(tokens), f, indent=1)


def _cask_db():
    """All casks from the local Homebrew API cache (kept current by "brew update")."""
    cache = subprocess.run(["brew", "--cache"], capture_output=True, text=True).stdout.strip()
    path = os.path.join(cache, "api", "cask.jws.json")
    if not os.path.exists(path):
        subprocess.run(["brew", "update"], capture_output=True, text=True, timeout=600)
    if not os.path.exists(path):
        raise UserError(M("nocat"))
    with open(path, encoding="utf-8") as f:
        data = json.load(f)
    payload = data.get("payload", data) if isinstance(data, dict) else data
    return json.loads(payload) if isinstance(payload, str) else payload


def _app_names(cask):
    """Names of the .app bundles a cask puts into /Applications."""
    names, pkg = [], False
    for art in cask.get("artifacts", []) or []:
        if not isinstance(art, dict):
            continue
        if "pkg" in art:
            pkg = True
        for a in art.get("app", []) or []:
            if isinstance(a, str):
                names.append(os.path.basename(a))
            elif isinstance(a, dict) and a.get("target"):
                names[-1:] = [os.path.basename(a["target"])]
    return names, pkg


def _installed_apps():
    apps = {}
    dirs = os.environ.get("UPDATER_APP_DIRS", "").split(":") if os.environ.get("UPDATER_APP_DIRS") else \
        ["/Applications", "/Applications/Utilities", os.path.join(HOME, "Applications")]
    for d in dirs:
        try:
            for n in os.listdir(d):
                if n.endswith(".app") and n != "Updater.app" and n not in apps:
                    apps[n] = os.path.join(d, n)
        except OSError:
            pass
    return apps


def scan():
    db = _cask_db()
    by_app, by_token = {}, {}
    for c in db:
        names, pkg = _app_names(c)
        info = {"token": c.get("token"), "name": (c.get("name") or [c.get("token")])[0],
                "desc": c.get("desc") or "", "auto_updates": bool(c.get("auto_updates")), "pkg": pkg,
                "apps": names}
        by_token[info["token"]] = info
        for n in names:
            by_app.setdefault(n.lower(), []).append(info)

    installed_tokens = [t for t in subprocess.run(["brew", "list", "--cask", "-1"], capture_output=True,
                                                  text=True).stdout.split() if t]
    managed = set()
    for t in installed_tokens:
        for n in by_token.get(t, {}).get("apps", []):
            managed.add(n.lower())

    procs = subprocess.run(["ps", "-axo", "command="], capture_output=True, text=True).stdout
    ignore = load_ignore()
    candidates = []
    for app, path in sorted(_installed_apps().items(), key=lambda x: x[0].lower()):
        if app.lower() in managed:
            continue
        if app.lower() in by_app:
            # Bei mehreren Treffern (z. B. firefox, firefox@beta) den normalen Cask bevorzugen
            info = sorted(by_app[app.lower()], key=lambda i: ("@" in i["token"], len(i["token"])))[0]
        else:
            # installer packages name no app – guess from the app name
            guess = app[:-4].lower().replace(" ", "-")
            info = by_token.get(guess)
            if not info or info["token"] in installed_tokens:
                continue
        appstore = os.path.isdir(os.path.join(path, "Contents", "_MASReceipt"))
        kind = "appstore" if appstore else "pkg" if info["pkg"] else "auto" if info["auto_updates"] else "ok"
        candidates.append(dict(info, app=app, kind=kind, ignored=info["token"] in ignore,
                               running=f"/{app}/Contents/MacOS/" in procs))

    formula_listed = any(e["cmd"].startswith("brew upgrade") and "--cask" not in e["cmd"] for e in load_entries())
    return {"candidates": candidates, "notListed": not_listed(installed_tokens, by_token),
            "formulaListed": formula_listed}


def add_entries(items):
    """Add list entries for casks (before a final "brew cleanup")."""
    entries = load_entries()
    have = {e["cmd"] for e in entries}
    new = []
    for it in items:
        cmd = it["cmd"] if it.get("cmd") else f"brew upgrade --cask {it['token']}"
        if cmd not in have:
            new.append({"product": it.get("name") or it.get("token"), "desc": it.get("desc", ""), "cmd": cmd,
                        "enabled": True})
            have.add(cmd)
    if not new:
        return 0
    pos = len(entries)
    if entries and entries[-1]["cmd"].strip() == "brew cleanup":
        pos -= 1
    entries[pos:pos] = new
    save_entries(entries)
    return len(new)


CATCH_ALL = ("brew upgrade --cask", "brew upgrade")


def migrate():
    """One-time additions to an existing list. Each step runs only once, so an
    entry the user deleted on purpose does not come back."""
    data = load_settings()
    done = set(data.get("migrations", []))
    msgs = []
    if "catchall" not in done and os.path.exists(CONF):
        entries = load_entries()
        if not any(e["cmd"].strip() in CATCH_ALL for e in entries):
            add_entries([{"name": M("catchName"), "desc": M("catchDesc"), "cmd": "brew upgrade --cask"}])
            msgs.append(M("catchAdded"))
        done.add("catchall")
    data["migrations"] = sorted(done)
    save_settings(data)
    return msgs


# --------------------------------------------- casks missing from the list
def not_listed(installed_tokens=None, by_token=None):
    """Installed casks that have no entry of their own in the list."""
    if installed_tokens is None:
        installed_tokens = [t for t in subprocess.run(["brew", "list", "--cask", "-1"], capture_output=True,
                                                      text=True).stdout.split() if t]
    listed = {e["cmd"].split()[-1] for e in load_entries() if e["cmd"].startswith("brew upgrade --cask ")}
    if by_token is None:
        by_token = {}
        try:
            cache = subprocess.run(["brew", "--cache"], capture_output=True, text=True).stdout.strip()
            path = os.path.join(cache, "api", "cask.jws.json")
            if os.path.exists(path):
                wanted = set(installed_tokens) - listed
                with open(path, encoding="utf-8") as f:
                    data = json.load(f)
                payload = data.get("payload", data) if isinstance(data, dict) else data
                for c in (json.loads(payload) if isinstance(payload, str) else payload):
                    if c.get("token") in wanted:
                        by_token[c["token"]] = {"token": c["token"], "name": (c.get("name") or [c["token"]])[0],
                                                "desc": c.get("desc") or ""}
        except Exception:
            pass
    return [dict(by_token.get(t, {"token": t, "name": t, "desc": ""}), token=t)
            for t in installed_tokens if t not in listed]


# ----------------------------------------------------- health check (doctor)
DOCTOR = {"running": False, "rc": None, "warnings": 0, "output": "", "finished": None}


def _log(text):
    stamp = datetime.datetime.now().strftime("%Y-%m-%d %H:%M:%S")
    os.makedirs(os.path.dirname(LOG), exist_ok=True)
    with open(LOG, "a", encoding="utf-8") as f:
        for line in text.splitlines() or [""]:
            f.write(f"{stamp}  {line}\n")


def start_doctor():
    with RUN_LOCK:
        if RUN["running"] or ADOPT["running"] or DOCTOR["running"]:
            raise UserError(M("busy"))
        DOCTOR.update(running=True, rc=None, warnings=0, output="", finished=None)
    threading.Thread(target=_doctor, daemon=True).start()


def _doctor():
    try:
        r = subprocess.run(["brew", "doctor"], capture_output=True, text=True, timeout=600)
        out = ((r.stdout or "") + (r.stderr or "")).strip()
        rc = r.returncode
    except Exception as e:  # brew missing, timeout …
        out, rc = str(e), 1
    warnings = len(re.findall(r"^Warning:", out, re.M))
    if rc and not warnings:
        warnings = 1
    _log("===== brew doctor =====\n" + out + f"\n===== brew doctor: {warnings} =====")
    DOCTOR.update(running=False, rc=rc, warnings=warnings, output=out, finished=time.time())


def start_adopt(items, force):
    with RUN_LOCK:
        if RUN["running"] or ADOPT["running"]:
            raise UserError(M("busy"))
        items = [i for i in items if i.get("token") and i.get("app")]
        if not items:
            raise UserError(M("noapps"))
        try:
            offset = os.path.getsize(LOG)
        except OSError:
            offset = 0
        keys = [i["token"] for i in items]
        ADOPT.update(running=True, keys=keys, status={k: "waiting" for k in keys}, msg={}, lines=[],
                     log_offset=offset, started=time.time(), meta={i["token"]: i for i in items}, added=[])
        args = [f"{i['token']}:{1 if force else 0}:{i['app']}" for i in items]
        proc = subprocess.Popen(["/bin/bash", ADOPTER, *args], stdout=subprocess.PIPE,
                                stderr=subprocess.STDOUT, text=True)
    threading.Thread(target=_follow_adopt, args=(proc,), daemon=True).start()


def _follow_adopt(proc):
    for line in proc.stdout:
        line = line.rstrip("\n")
        ADOPT["lines"].append(line)
        sym, _, rest = line.partition(" ")
        token, _, text = rest.partition(" ")
        if token in ADOPT["status"]:
            ADOPT["status"][token] = {"▶": "running", "✓": "ok", "✗": "error"}.get(sym, ADOPT["status"][token])
            if text:
                ADOPT["msg"][token] = text
    proc.wait()
    ok = [ADOPT["meta"][k] for k, v in ADOPT["status"].items() if v == "ok"]
    try:
        add_entries(ok)
        ADOPT["added"] = [i["token"] for i in ok]
    finally:
        ADOPT["running"] = False


# --------------------------------------------------------------------- server
class Handler(BaseHTTPRequestHandler):
    server_version = "Updater"

    def log_message(self, *args):
        pass

    def _host_ok(self):
        return self.headers.get("Host", "") in (f"127.0.0.1:{PORT}", f"localhost:{PORT}")

    def _token_ok(self):
        return secrets.compare_digest(self.headers.get("X-Token", ""), TOKEN)

    def _send(self, code, body, ctype="application/json; charset=utf-8"):
        if isinstance(body, (dict, list)):
            body = json.dumps(body, ensure_ascii=False)
        data = body.encode("utf-8") if isinstance(body, str) else body
        self.send_response(code)
        self.send_header("Content-Type", ctype)
        self.send_header("Content-Length", str(len(data)))
        self.send_header("Cache-Control", "no-store")
        self.send_header("X-Frame-Options", "DENY")
        self.end_headers()
        self.wfile.write(data)

    def _state(self):
        s = load_schedule()
        return {"entries": load_entries(), "schedule": s, "nextRun": next_run(s), "lastRun": last_run(), "lang": get_lang(),
                "run": {k: RUN[k] for k in ("running", "ids", "status", "rc", "message")}}

    def do_GET(self):
        if not self._host_ok():
            return self._send(403, {"error": "forbidden"})
        u = urlparse(self.path)
        if u.path == "/":
            if not secrets.compare_digest(parse_qs(u.query).get("t", [""])[0], TOKEN):
                return self._send(403, "<h3>" + M("open") + "</h3>",
                                  "text/html; charset=utf-8")
            with open(HTML, encoding="utf-8") as f:
                return self._send(200, f.read(), "text/html; charset=utf-8")
        if not self._token_ok():
            return self._send(403, {"error": "forbidden"})
        if u.path == "/api/ping":
            return self._send(200, {"ok": True})
        if u.path == "/api/state":
            return self._send(200, self._state())
        if u.path == "/api/run":
            out = {k: RUN[k] for k in ("running", "ids", "status", "rc", "message", "lines")}
            out["log"] = read_log(RUN["log_offset"]) if RUN["started"] else ""
            return self._send(200, out)
        if u.path == "/api/scan":
            try:
                return self._send(200, scan())
            except Exception as e:
                return self._send(500, {"error": str(e)})
        if u.path == "/api/adopt":
            out = {k: ADOPT[k] for k in ("running", "keys", "status", "msg", "added")}
            out["log"] = read_log(ADOPT["log_offset"]) if ADOPT["started"] else ""
            return self._send(200, out)
        if u.path == "/api/doctor":
            return self._send(200, DOCTOR)
        if u.path == "/api/log":
            return self._send(200, {"log": read_log()})
        if u.path == "/api/outdated":
            try:
                return self._send(200, outdated())
            except Exception as e:
                return self._send(500, {"error": str(e)})
        return self._send(404, {"error": "not found"})

    def do_POST(self):
        if not (self._host_ok() and self._token_ok()
                and self.headers.get("Content-Type", "").startswith("application/json")):
            return self._send(403, {"error": "forbidden"})
        length = int(self.headers.get("Content-Length", "0") or 0)
        if length > 1_000_000:
            return self._send(413, {"error": "too large"})
        try:
            body = json.loads(self.rfile.read(length) or b"{}")
        except ValueError:
            return self._send(400, {"error": M("baddata")})
        path = urlparse(self.path).path
        try:
            if path == "/api/entries":
                if RUN["running"] or ADOPT["running"]:
                    raise UserError(M("locked"))
                save_entries(body.get("entries", []))
                RUN.update(ids=[], status={})  # Positionen haben sich evtl. verschoben
                return self._send(200, self._state())
            if path == "/api/run":
                start_run([int(i) for i in body.get("ids", [])])
                return self._send(200, {"ok": True})
            if path == "/api/settings":
                set_lang(str(body.get("lang", "")))
                return self._send(200, {"ok": True})
            if path == "/api/adopt":
                start_adopt(body.get("items", []), bool(body.get("force")))
                return self._send(200, {"ok": True})
            if path == "/api/addentries":
                if RUN["running"] or ADOPT["running"]:
                    raise UserError(M("locked"))
                add_entries(body.get("items", []))
                return self._send(200, self._state())
            if path == "/api/doctor":
                start_doctor()
                return self._send(200, {"ok": True})
            if path == "/api/nldismiss":
                data = load_settings()
                data["nlDismissed"] = sorted(set(data.get("nlDismissed", [])) | {str(t) for t in body.get("tokens", [])})
                save_settings(data)
                return self._send(200, {"ok": True})
            if path == "/api/ignore":
                ig = load_ignore()
                (ig.add if body.get("ignore", True) else ig.discard)(str(body.get("token", "")))
                save_ignore(ig)
                return self._send(200, {"ok": True})
            if path == "/api/schedule":
                apply_schedule(body)
                return self._send(200, self._state())
            if path == "/api/openlog":
                subprocess.Popen(["open", "-a", "Console", LOG])
                return self._send(200, {"ok": True})
            if path == "/api/editconf":
                subprocess.Popen(["open", "-e", CONF])
                return self._send(200, {"ok": True})
            if path == "/api/quit":
                self._send(200, {"ok": True})
                threading.Thread(target=self.server.shutdown, daemon=True).start()
                return None
        except Exception as e:
            return self._send(400, {"error": str(e)})
        return self._send(404, {"error": "not found"})


def main():
    global PORT
    server = None
    for p in range(BASE_PORT, BASE_PORT + 20):
        try:
            server = ThreadingHTTPServer(("127.0.0.1", p), Handler)
            PORT = p
            break
        except OSError:
            continue
    if server is None:
        sys.exit("Kein freier Port gefunden.")
    server.daemon_threads = True
    old = os.umask(0o077)
    with open(STATEFILE, "w") as f:
        f.write(f"{PORT} {TOKEN}\n")
    os.umask(old)
    atexit.register(lambda: os.path.exists(STATEFILE) and os.remove(STATEFILE))
    print(f"Updater-Oberfläche: http://127.0.0.1:{PORT}/?t={TOKEN}", flush=True)
    server.serve_forever()


if __name__ == "__main__":
    if sys.argv[1:2] == ["--set-lang"]:          # from the installer: set language
        set_lang(sys.argv[2])
    elif sys.argv[1:] == ["--migrate"]:             # from the installer: one-time list additions
        for msg in migrate():
            print(msg)
    elif sys.argv[1:] == ["--install-schedule"]:   # from the installer: (re)create schedule
        nxt = next_run(apply_schedule(load_schedule()))
        if nxt:
            fmt = {"de": "%d.%m.%Y, %H:%M", "fr": "%d/%m/%Y %H:%M"}.get(get_lang(), "%Y-%m-%d %H:%M")
            nxt = datetime.datetime.strptime(nxt, "%Y-%m-%d %H:%M").strftime(fmt)
        print(M("next").format(nxt) if nxt else M("off"))
    else:
        main()
__GUI_PY__
cat > "$UPD_DIR/gui/index.html" <<'__INDEX_HTML__'
<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Updater</title>
<style>
  :root {
    --bg: #f5f5f7; --card: #ffffff; --text: #1d1d1f; --muted: #6e6e73; --line: #e5e5ea;
    --accent: #0a84ff; --accent-weak: #e8f2ff; --ok: #248a3d; --ok-weak: #e6f4ea;
    --warn: #b25000; --warn-weak: #fff3e0; --err: #d70015; --err-weak: #fde8ea;
    --mono: ui-monospace, "SF Mono", Menlo, monospace;
  }
  @media (prefers-color-scheme: dark) {
    :root {
      --bg: #1c1c1e; --card: #2c2c2e; --text: #f5f5f7; --muted: #98989d; --line: #3a3a3c;
      --accent-weak: #0a3a6b; --ok: #30d158; --ok-weak: #123d20; --warn: #ffb340; --warn-weak: #4a3410;
      --err: #ff6961; --err-weak: #4d1a1a;
    }
  }
  * { box-sizing: border-box; }
  body { margin: 0; font: 14px/1.4 -apple-system, BlinkMacSystemFont, "Helvetica Neue", sans-serif;
         background: var(--bg); color: var(--text); -webkit-font-smoothing: antialiased; }
  main { max-width: 1120px; margin: 0 auto; padding: 24px 24px 40px; }
  header { display: flex; align-items: center; gap: 12px 16px; margin-bottom: 20px; flex-wrap: wrap; }
  header .title { flex: 1 1 250px; min-width: 250px; }
  header .sub { white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
  header .logo { width: 44px; height: 44px; border-radius: 11px; flex: none;
                 background: linear-gradient(160deg, #3aa0ff, #0060df); display: grid; place-items: center; }
  header h1 { font-size: 22px; margin: 0; letter-spacing: -.01em; }
  header .sub { color: var(--muted); font-size: 13px; }
  header .actions { display: flex; gap: 8px; flex: none; flex-wrap: wrap; margin-left: auto; }
  button { font: inherit; border: 1px solid var(--line); background: var(--card); color: var(--text);
           padding: 6px 14px; border-radius: 8px; cursor: pointer; white-space: nowrap; }
  button:hover:not(:disabled) { border-color: var(--muted); }
  button.primary { background: var(--accent); border-color: var(--accent); color: #fff; font-weight: 600; }
  button.primary:hover:not(:disabled) { filter: brightness(1.08); }
  button:disabled { opacity: .45; cursor: default; }
  button.icon { padding: 3px 7px; border: none; background: transparent; color: var(--muted); border-radius: 6px; }
  button.icon:hover:not(:disabled) { background: var(--bg); color: var(--text); }
  .card { background: var(--card); border-radius: 12px; box-shadow: 0 1px 2px rgba(0,0,0,.06);
          margin-bottom: 18px; overflow: hidden; }
  .card > h2 { font-size: 13px; text-transform: uppercase; letter-spacing: .05em; color: var(--muted);
               margin: 0; padding: 14px 18px 10px; display: flex; align-items: center; gap: 10px; }
  .card > h2 .right { margin-left: auto; text-transform: none; letter-spacing: 0; font-weight: 400; }
  table { width: 100%; border-collapse: collapse; }
  th { text-align: left; font-weight: 500; color: var(--muted); font-size: 12px; padding: 6px 10px;
       border-bottom: 1px solid var(--line); }
  td { padding: 9px 10px; border-bottom: 1px solid var(--line); vertical-align: middle; }
  tr:last-child td { border-bottom: none; }
  tr.off td:not(.keep) { opacity: .45; }
  td.sel { width: 36px; padding-left: 18px; }
  td.prod b { display: block; font-weight: 600; }
  td.prod span { color: var(--muted); font-size: 12.5px; }
  td.cmd code { font-family: var(--mono); font-size: 12px; background: var(--bg); padding: 2px 6px;
                border-radius: 5px; color: var(--muted); word-break: break-all; }
  td.status { width: 170px; }
  td.tools { width: 150px; text-align: right; white-space: nowrap; padding-right: 14px; }
  .chip { display: inline-flex; align-items: center; gap: 5px; font-size: 12px; padding: 2px 9px;
          border-radius: 99px; background: var(--bg); color: var(--muted); white-space: nowrap; }
  .chip.ok { background: var(--ok-weak); color: var(--ok); }
  .chip.upd { background: var(--warn-weak); color: var(--warn); }
  .chip.run { background: var(--accent-weak); color: var(--accent); }
  .chip.err { background: var(--err-weak); color: var(--err); }
  .spin { width: 10px; height: 10px; border: 2px solid currentColor; border-right-color: transparent;
          border-radius: 50%; animation: s .8s linear infinite; }
  @keyframes s { to { transform: rotate(360deg); } }
  input[type=checkbox] { width: 16px; height: 16px; accent-color: var(--accent); }
  .switch { position: relative; display: inline-block; width: 34px; height: 20px; vertical-align: middle; }
  .switch input { opacity: 0; width: 0; height: 0; }
  .switch span { position: absolute; inset: 0; background: var(--line); border-radius: 99px; transition: .2s; cursor: pointer; }
  .switch span::before { content: ""; position: absolute; width: 16px; height: 16px; left: 2px; top: 2px;
                         background: #fff; border-radius: 50%; transition: .2s; box-shadow: 0 1px 2px rgba(0,0,0,.3); }
  .switch input:checked + span { background: var(--ok); }
  .switch input:checked + span::before { transform: translateX(14px); }
  .foot { padding: 12px 18px; display: flex; gap: 8px; align-items: center; border-top: 1px solid var(--line); flex-wrap: wrap; }
  .foot .muted { color: var(--muted); font-size: 13px; }
  .sched { padding: 6px 18px 18px; display: flex; gap: 14px; align-items: center; flex-wrap: wrap; }
  .sched label { display: flex; align-items: center; gap: 8px; }
  select, input[type=time], input[type=text] { font: inherit; padding: 5px 8px; border-radius: 7px;
       border: 1px solid var(--line); background: var(--card); color: var(--text); }
  .next { width: 100%; color: var(--muted); font-size: 13px; }
  .next b { color: var(--text); font-weight: 600; }
  pre { margin: 0; padding: 14px 18px; font: 12px/1.45 var(--mono); max-height: 320px; overflow: auto;
        background: var(--bg); border-top: 1px solid var(--line); white-space: pre-wrap; word-break: break-word; }
  .banner { padding: 10px 18px; font-size: 13px; border-top: 1px solid var(--line); }
  .banner.ok { background: var(--ok-weak); color: var(--ok); }
  .banner.err { background: var(--err-weak); color: var(--err); }
  .banner.info { background: var(--accent-weak); color: var(--accent); }
  .banner.warn { background: var(--warn-weak); color: var(--warn); }
  dialog { border: none; border-radius: 14px; padding: 0; width: min(520px, 92vw); background: var(--card);
           color: var(--text); box-shadow: 0 20px 60px rgba(0,0,0,.3); }
  dialog::backdrop { background: rgba(0,0,0,.3); }
  dialog form { padding: 20px 22px; display: grid; gap: 12px; }
  dialog h3 { margin: 0 0 4px; font-size: 17px; }
  dialog label { display: grid; gap: 4px; font-size: 12.5px; color: var(--muted); }
  dialog input[type=text] { width: 100%; color: var(--text); }
  dialog input.mono { font-family: var(--mono); font-size: 12.5px; }
  dialog .hint { font-size: 12px; color: var(--muted); }
  dialog .hint a { color: var(--accent); cursor: pointer; }
  dialog .btns { display: flex; justify-content: flex-end; gap: 8px; margin-top: 6px; }
  .toast { position: fixed; bottom: 18px; left: 50%; transform: translateX(-50%); background: #1d1d1f; color: #fff;
           padding: 9px 16px; border-radius: 9px; font-size: 13px; opacity: 0; transition: opacity .25s; pointer-events: none; }
  .toast.show { opacity: .95; }
  .offline { position: sticky; top: 0; z-index: 5; background: var(--warn-weak); color: var(--warn);
             text-align: center; padding: 8px; font-size: 13px; }
  .intro { padding: 0 18px 16px; color: var(--muted); font-size: 13px; max-width: 760px; }
  #nlBanner .nl { padding: 12px 18px; border-top: 1px solid var(--line); display: flex; gap: 10px; align-items: center; flex-wrap: wrap; font-size: 13px; }
  #nlBanner .nl > span { flex: 1; min-width: 240px; }
  #nlBanner .nl code { font-family: var(--mono); font-size: 12px; background: var(--bg); padding: 1px 6px; border-radius: 5px; }
  #notListed .nl { padding: 12px 18px; border-top: 1px solid var(--line); display: flex; gap: 10px; align-items: center; flex-wrap: wrap; font-size: 13px; }
  #notListed .nl code { font-family: var(--mono); font-size: 12px; background: var(--bg); padding: 1px 6px; border-radius: 5px; }
  details { border-top: 1px solid var(--line); padding: 10px 18px; font-size: 13px; }
  details summary { cursor: pointer; }
  details .ig { display: flex; align-items: center; gap: 10px; padding: 4px 0; }
  .note { display: block; font-size: 11.5px; color: var(--muted); margin-top: 3px; max-width: 260px; }
  .bye { text-align: center; padding: 80px 20px; color: var(--muted); }
  header h1 { display: flex; align-items: center; gap: 12px; }
  .langs { display: inline-flex; gap: 5px; }
  .langs button { width: 28px; height: 28px; padding: 0; border-radius: 50%; font-size: 10.5px; font-weight: 600;
                  letter-spacing: .03em; text-transform: uppercase; color: var(--muted); background: transparent;
                  border: 1px solid var(--line); line-height: 1; }
  .langs button:hover { color: var(--text); border-color: var(--muted); }
  .langs button[aria-pressed=true] { background: var(--accent); border-color: var(--accent); color: #fff; }
</style>
</head>
<body>
<main id="app">
  <header>
    <div class="logo"><svg width="26" height="26" viewBox="0 0 24 24" fill="none" stroke="#fff" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><path d="M20 11a8 8 0 0 0-14.3-4.9L4 8"/><path d="M4 3v5h5"/><path d="M4 13a8 8 0 0 0 14.3 4.9L20 16"/><path d="M20 21v-5h-5"/></svg></div>
    <div class="title">
      <h1>Updater <span class="langs" id="lang" role="group" aria-label="Language">
        <button type="button" data-lang="de" title="Deutsch" lang="de">de</button><button type="button" data-lang="en" title="English" lang="en">en</button><button type="button" data-lang="fr" title="Français" lang="fr">fr</button></span></h1>
      <div class="sub" id="lastrun">–</div>
    </div>
    <div class="actions">
      <button id="btnDoctor" data-i18n="doctor" data-i18n-title="doctorTip"></button>
      <button id="btnCheck" data-i18n="check" data-i18n-title="checkTip"></button>
      <button id="btnRunAll" data-i18n="runAll"></button>
      <button id="btnRunSel" class="primary"></button>
    </div>
  </header>

  <section class="card">
    <h2><span data-i18n="programs"></span> <span class="right" id="checked"></span></h2>
    <table>
      <thead><tr>
        <th class="sel"><input type="checkbox" id="selAll" data-i18n-title="selectAll"></th>
        <th data-i18n="colProduct"></th><th data-i18n="colCommand"></th><th data-i18n="colStatus"></th>
        <th style="text-align:right;padding-right:14px" data-i18n="colTools"></th>
      </tr></thead>
      <tbody id="rows"></tbody>
    </table>
    <div id="runBanner"></div>
    <div id="nlBanner"></div>
    <div class="foot">
      <button id="btnAdd" data-i18n="addEntry"></button>
      <button id="btnEditConf" data-i18n="editText" data-i18n-title="editTextTip"></button>
      <span class="muted" id="selInfo"></span>
    </div>
  </section>

  <section class="card" id="adoptCard">
    <h2><span data-i18n="adoptTitle"></span>
      <span class="right"><button id="btnScan" data-i18n="scan"></button></span></h2>
    <div class="intro" data-i18n="adoptIntro"></div>
    <div id="adoptBody" hidden>
      <table>
        <thead><tr><th class="sel"><input type="checkbox" id="adSelAll" data-i18n-title="selectAll"></th>
          <th data-i18n="colApp"></th><th data-i18n="colCask"></th><th data-i18n="colNote"></th>
          <th style="text-align:right;padding-right:14px" data-i18n="colAction"></th></tr></thead>
        <tbody id="adRows"></tbody>
      </table>
      <div id="adoptBanner"></div>
      <div class="foot">
        <label class="muted" data-i18n-title="forceTip"><input type="checkbox" id="adForce" checked> <span data-i18n="force"></span></label>
        <span style="flex:1"></span>
        <button id="btnAdopt" class="primary" disabled></button>
      </div>
      <div id="notListed"></div>
      <details id="ignoredBox" hidden><summary class="muted" data-i18n="hiddenApps"></summary><div id="ignoredList"></div></details>
    </div>
  </section>

  <section class="card">
    <h2 data-i18n="schedTitle"></h2>
    <div class="sched">
      <label><span class="switch"><input type="checkbox" id="schOn"><span></span></span> <span data-i18n="schedOn"></span></label>
      <label><span data-i18n="schedOnDay"></span> <select id="schDay"></select></label>
      <label><span data-i18n="schedAt"></span> <input type="time" id="schTime" step="60"> <span data-i18n="schedClock"></span></label>
      <button id="btnSched" class="primary" disabled data-i18n="save"></button>
      <div class="next" id="next"></div>
    </div>
  </section>

  <section class="card">
    <h2><span data-i18n="logTitle"></span>
      <span class="right"><button id="btnLog" data-i18n="openLog"></button></span></h2>
    <pre id="log">–</pre>
  </section>

  <div style="text-align:center"><button id="btnQuit" class="icon" data-i18n="closeWin"></button></div>
</main>

<dialog id="dlg">
  <form method="dialog" id="dlgForm">
    <h3 id="dlgTitle"></h3>
    <label><span data-i18n="colProduct"></span><input type="text" id="fProd" required data-i18n-ph="phProduct"></label>
    <label><span data-i18n="fDesc"></span><input type="text" id="fDesc" data-i18n-ph="phDesc"></label>
    <label><span data-i18n="colCommand"></span><input type="text" id="fCmd" class="mono" required placeholder="brew upgrade --cask spotify"></label>
    <div class="hint"><span data-i18n="templates"></span>
      <a data-t="cask" data-i18n="tplCask"></a> ·
      <a data-t="formula" data-i18n="tplFormula"></a> ·
      <a data-t="all" data-i18n="tplAll"></a> ·
      <a data-t="mas">App Store (mas)</a></div>
    <div class="btns">
      <button type="button" id="dlgCancel" data-i18n="cancel"></button>
      <button type="submit" class="primary" value="ok" data-i18n="apply"></button>
    </div>
  </form>
</dialog>
<div class="toast" id="toast"></div>

<script>
// ============================================================== translations
const I18N = {
  de: {
    check: 'Nach Updates suchen', checkTip: 'Fragt Homebrew, für welche Programme es neue Versionen gibt', checking: 'Prüfe …',
    runAll: 'Alle aktualisieren', runSel: n => `Ausgewählte aktualisieren (${n})`, running: 'Update läuft …',
    programs: 'Programme', selectAll: 'Alle auswählen', colProduct: 'Produkt', colCommand: 'Befehl', colStatus: 'Status',
    colTools: 'Aktiv · Bearbeiten', addEntry: '+ Eintrag hinzufügen', editText: 'Als Text bearbeiten',
    editTextTip: 'Die Liste als Textdatei in TextEdit öffnen',
    adoptTitle: 'Programme zu Homebrew überführen', scan: 'Installierte Programme prüfen', rescan: 'Erneut prüfen',
    adoptIntro: 'Findet Programme in deinem Programme-Ordner, die du von Hand installiert hast, die es aber auch bei Homebrew gibt. Nach der Übernahme hält der Updater sie automatisch aktuell. Einstellungen und Daten der Programme bleiben dabei erhalten.',
    colApp: 'Programm', colCask: 'Homebrew-Name', colNote: 'Hinweis', colAction: 'Aktion',
    force: 'Bei abweichender Version neueste Version installieren',
    forceTip: 'Entspricht die installierte Version nicht genau der aktuellen Homebrew-Version, wird die neueste Version darüber installiert – Einstellungen und Daten bleiben erhalten.',
    adoptSel: n => `Ausgewählte übernehmen (${n})`, adopting: 'Übernahme läuft …', hiddenApps: 'Ausgeblendete Programme',
    schedTitle: 'Automatischer Lauf', schedOn: 'Wöchentlich automatisch aktualisieren', schedOnDay: 'am', schedAt: 'um',
    schedClock: 'Uhr', save: 'Speichern', logTitle: 'Protokoll', openLog: 'Ganzes Protokoll öffnen', closeWin: 'Fenster schließen',
    fDesc: 'Was es macht', phProduct: 'z. B. Spotify', phDesc: 'z. B. Musik-Streaming', templates: 'Vorlagen:',
    tplAll: 'Alles auf einmal', allName: 'Homebrew', allDesc: 'Alle Programme und Apps auf einmal',
    doctor: 'Gesundheitscheck', doctorTip: 'Prüft mit „brew doctor“, ob Homebrew richtig eingerichtet ist – ändert nichts',
    doctorRunning: 'Prüfe Homebrew …', doctorToastOk: 'Homebrew ist in Ordnung', doctorToastWarn: n => `Homebrew: ${n} Hinweis${n > 1 ? 'e' : ''} – siehe unter der Liste`, doctorOk: 'Gesundheitscheck: Homebrew ist in Ordnung.',
    doctorWarn: n => `Gesundheitscheck: Homebrew meldet ${n} Hinweis${n > 1 ? 'e' : ''} – Details im Protokoll unten. Updates funktionieren meist trotzdem.`,
    nlHint: n => `${n} Homebrew-App${n > 1 ? 's stehen' : ' steht'} nicht einzeln in deiner Liste:`,
    nlCatch: 'Sie werden über „brew upgrade --cask“ mit aktualisiert.', nlAdd: 'Einzeln hinzufügen', nlDismiss: 'Nicht mehr anzeigen',
    tplCask: 'Homebrew-App', tplFormula: 'Kommandozeilen-Programm', cancel: 'Abbrechen', apply: 'Übernehmen',
    dlgAdd: 'Eintrag hinzufügen', dlgEdit: 'Eintrag bearbeiten',
    days: ['Sonntag', 'Montag', 'Dienstag', 'Mittwoch', 'Donnerstag', 'Freitag', 'Samstag'],
    stRunning: 'läuft …', stWaiting: 'wartet', stDone: '✓ erledigt', stError: '✗ Fehler', stSkipped: 'übersprungen',
    stDisabled: 'deaktiviert', stCurrent: 'aktuell', stUpdate: t => `Update: ${t}`, nUpdates: n => `${n} Update${n > 1 ? 's' : ''}`,
    tipEnabled: 'Aktiv: wird bei „Alle“ und beim automatischen Lauf ausgeführt', tipUp: 'Nach oben', tipDown: 'Nach unten',
    tipEdit: 'Bearbeiten', tipDel: 'Löschen', emptyList: 'Die Liste ist leer.',
    selInfo: (a, d) => `${a} aktiv · ${d} deaktiviert`, checkedAt: t => `Stand der Prüfung: ${t}`,
    lastRun: (t, r) => `Letzter Lauf: ${t} · ${r}`, allOk: n => `alle ${n} erfolgreich`, nErrors: n => `${n} Fehler`,
    noRun: 'Noch kein Update-Lauf protokolliert', notSaved: 'Noch nicht gespeichert.',
    nextOff: 'Automatischer Lauf ist ausgeschaltet.', nextRun: w => `Nächster automatischer Lauf: <b>${w}</b>`,
    today: 'heute', tomorrow: 'morgen', at: 'um', clockSuffix: ' Uhr', noLog: 'Noch keine Einträge.',
    bannerRunning: 'Update läuft – Fenster kann offen bleiben. Falls nötig, fragt ein Fenster nach deinem Mac-Passwort.',
    bannerBusy: 'Es läuft gerade schon ein Update (z. B. der automatische Lauf). Bitte später erneut versuchen.',
    bannerSomeFail: (o, b) => `${o} erfolgreich, ${b} fehlgeschlagen – Details im Protokoll unten.`,
    bannerAllOk: n => `Fertig: alle ${n} Updates erfolgreich.`,
    toastUpdates: n => n ? `${n} Update${n > 1 ? 's' : ''} verfügbar` : 'Alles aktuell', checkFailed: 'Prüfung fehlgeschlagen: ',
    kOk: 'empfohlen', kAuto: 'aktualisiert sich selbst', kAutoNote: 'Übernahme möglich, aber meist nicht nötig.',
    kPkg: 'Installationspaket', kPkgNote: 'Wird neu installiert und greift ins System ein – nur übernehmen, wenn du sicher bist.',
    kStore: 'App Store', kStoreNote: 'Wird über den App Store aktualisiert.',
    adRunning: 'wird übernommen …', adIsRunning: '⚠︎ läuft gerade – vor der Übernahme beenden', hide: 'Ausblenden',
    hideTip: 'Nicht mehr vorschlagen', unhide: 'wieder anzeigen', noCandidates: 'Keine weiteren Programme gefunden, die Homebrew übernehmen kann. 🎉',
    notListed: 'Schon über Homebrew installiert, aber nicht in deiner Update-Liste:', addToList: 'Zur Update-Liste hinzufügen',
    noFormula: 'Kommandozeilen-Programme (<code>brew install …</code>) werden noch nicht aktualisiert.',
    addFormula: '„brew upgrade --formula“ hinzufügen', added: 'Zur Update-Liste hinzugefügt',
    formulaName: 'Homebrew-Programme', formulaDesc: 'Alle Kommandozeilen-Programme',
    confirmRunning: l => `Bitte zuerst beenden: ${l}\n\nTrotzdem fortfahren? (Laufende Programme werden übersprungen.)`,
    confirmPkg: l => `${l}: wird über ein Installationspaket neu installiert. Fortfahren?`,
    bannerAdopting: 'Übernahme läuft. Falls nötig, fragt ein Fenster nach deinem Mac-Passwort.',
    adoptSomeFail: (o, b) => `${o} übernommen, ${b} nicht möglich – Gründe stehen in der Spalte „Hinweis“.`,
    adoptAllOk: n => `Fertig: ${n} Programm${n === 1 ? '' : 'e'} übernommen und in die Update-Liste eingetragen.`,
    AD_ADOPTED: 'übernommen', AD_ALREADY: 'war bereits übernommen', AD_FORCED: 'neueste Version installiert',
    AD_RUNNING: 'läuft gerade – bitte beenden und erneut versuchen', AD_FORCEFAIL: 'Installation fehlgeschlagen – Details im Protokoll',
    AD_DIFFERS: 'installierte Version weicht ab – mit „neueste Version installieren“ erneut versuchen',
    confirmDel: p => `„${p}“ aus der Liste entfernen?\n(Das Programm selbst bleibt installiert.)`,
    toastTextEdit: 'Liste in TextEdit geöffnet – nach dem Speichern hier neu laden (⌘R)', toastSched: 'Zeitplan gespeichert',
    offline: 'Verbindung zum Updater-Dienst unterbrochen – verbinde neu …',
    offlineErr: 'Keine Verbindung zum Updater-Dienst. Er wird gerade neu verbunden – bitte gleich noch einmal versuchen.',
    noConn: 'Keine Verbindung', noConnHint: 'Bitte den Updater über das Symbol auf dem Schreibtisch neu öffnen.', error: 'Fehler',
  },
  en: {
    check: 'Check for updates', checkTip: 'Asks Homebrew which apps have new versions', checking: 'Checking …',
    runAll: 'Update all', runSel: n => `Update selected (${n})`, running: 'Updating …',
    programs: 'Apps', selectAll: 'Select all', colProduct: 'Product', colCommand: 'Command', colStatus: 'Status',
    colTools: 'Active · Edit', addEntry: '+ Add entry', editText: 'Edit as text', editTextTip: 'Open the list as a text file in TextEdit',
    adoptTitle: 'Move apps to Homebrew', scan: 'Scan installed apps', rescan: 'Scan again',
    adoptIntro: 'Finds apps in your Applications folder that you installed manually but that are also available on Homebrew. Once moved, Updater keeps them up to date automatically. App settings and data are kept.',
    colApp: 'App', colCask: 'Homebrew name', colNote: 'Note', colAction: 'Action',
    force: 'If the version differs, install the latest version',
    forceTip: 'If the installed version does not exactly match the current Homebrew version, the latest version is installed over it – settings and data are kept.',
    adoptSel: n => `Move selected (${n})`, adopting: 'Moving …', hiddenApps: 'Hidden apps',
    schedTitle: 'Automatic run', schedOn: 'Update automatically every week', schedOnDay: 'on', schedAt: 'at',
    schedClock: '', save: 'Save', logTitle: 'Log', openLog: 'Open full log', closeWin: 'Close window',
    fDesc: 'What it does', phProduct: 'e.g. Spotify', phDesc: 'e.g. Music streaming', templates: 'Templates:',
    tplAll: 'Everything at once', allName: 'Homebrew', allDesc: 'All tools and apps at once',
    doctor: 'Health check', doctorTip: 'Uses “brew doctor” to check that Homebrew is set up correctly – changes nothing',
    doctorRunning: 'Checking Homebrew …', doctorToastOk: 'Homebrew is fine', doctorToastWarn: n => `Homebrew: ${n} warning${n > 1 ? 's' : ''} – see below the list`, doctorOk: 'Health check: Homebrew is fine.',
    doctorWarn: n => `Health check: Homebrew reports ${n} warning${n > 1 ? 's' : ''} – details in the log below. Updates usually still work.`,
    nlHint: n => `${n} Homebrew app${n > 1 ? 's are' : ' is'} not listed individually:`,
    nlCatch: 'They are updated by “brew upgrade --cask”.', nlAdd: 'Add individually', nlDismiss: 'Don’t show again',
    tplCask: 'Homebrew app', tplFormula: 'Command-line tool', cancel: 'Cancel', apply: 'Apply',
    dlgAdd: 'Add entry', dlgEdit: 'Edit entry',
    days: ['Sunday', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday'],
    stRunning: 'running …', stWaiting: 'waiting', stDone: '✓ done', stError: '✗ error', stSkipped: 'skipped',
    stDisabled: 'disabled', stCurrent: 'up to date', stUpdate: t => `Update: ${t}`, nUpdates: n => `${n} update${n > 1 ? 's' : ''}`,
    tipEnabled: 'Active: included in “Update all” and the automatic run', tipUp: 'Move up', tipDown: 'Move down',
    tipEdit: 'Edit', tipDel: 'Delete', emptyList: 'The list is empty.',
    selInfo: (a, d) => `${a} active · ${d} disabled`, checkedAt: t => `Checked at ${t}`,
    lastRun: (t, r) => `Last run: ${t} · ${r}`, allOk: n => `all ${n} succeeded`, nErrors: n => `${n} failed`,
    noRun: 'No update run logged yet', notSaved: 'Not saved yet.',
    nextOff: 'Automatic run is turned off.', nextRun: w => `Next automatic run: <b>${w}</b>`,
    today: 'today', tomorrow: 'tomorrow', at: 'at', clockSuffix: '', noLog: 'No entries yet.',
    bannerRunning: 'Update running – you can keep this window open. If needed, a dialog will ask for your Mac password.',
    bannerBusy: 'Another update is already running (e.g. the automatic run). Please try again later.',
    bannerSomeFail: (o, b) => `${o} succeeded, ${b} failed – see the log below for details.`,
    bannerAllOk: n => `Done: all ${n} updates succeeded.`,
    toastUpdates: n => n ? `${n} update${n > 1 ? 's' : ''} available` : 'Everything is up to date', checkFailed: 'Check failed: ',
    kOk: 'recommended', kAuto: 'updates itself', kAutoNote: 'Can be moved, but usually not necessary.',
    kPkg: 'Installer package', kPkgNote: 'Will be reinstalled and changes system components – only move it if you are sure.',
    kStore: 'App Store', kStoreNote: 'Updated by the App Store.',
    adRunning: 'moving …', adIsRunning: '⚠︎ currently running – quit it before moving', hide: 'Hide',
    hideTip: 'Don’t suggest again', unhide: 'show again', noCandidates: 'No more apps found that Homebrew can take over. 🎉',
    notListed: 'Installed with Homebrew but not in your update list:', addToList: 'Add to update list',
    noFormula: 'Command-line tools (<code>brew install …</code>) are not being updated yet.',
    addFormula: 'Add “brew upgrade --formula”', added: 'Added to the update list',
    formulaName: 'Homebrew tools', formulaDesc: 'All command-line tools',
    confirmRunning: l => `Please quit first: ${l}\n\nContinue anyway? (Running apps will be skipped.)`,
    confirmPkg: l => `${l}: will be reinstalled from an installer package. Continue?`,
    bannerAdopting: 'Moving apps. If needed, a dialog will ask for your Mac password.',
    adoptSomeFail: (o, b) => `${o} moved, ${b} not possible – see the “Note” column for reasons.`,
    adoptAllOk: n => `Done: ${n} app${n === 1 ? '' : 's'} moved and added to the update list.`,
    AD_ADOPTED: 'moved', AD_ALREADY: 'was already moved', AD_FORCED: 'latest version installed',
    AD_RUNNING: 'currently running – please quit it and try again', AD_FORCEFAIL: 'installation failed – see the log',
    AD_DIFFERS: 'installed version differs – try again with “install the latest version”',
    confirmDel: p => `Remove “${p}” from the list?\n(The app itself stays installed.)`,
    toastTextEdit: 'List opened in TextEdit – reload here after saving (⌘R)', toastSched: 'Schedule saved',
    offline: 'Connection to the Updater service lost – reconnecting …',
    offlineErr: 'No connection to the Updater service. Reconnecting – please try again in a moment.',
    noConn: 'No connection', noConnHint: 'Please reopen Updater using the icon on your desktop.', error: 'Error',
  },
  fr: {
    check: 'Rechercher des mises à jour', checkTip: 'Demande à Homebrew quelles applications ont une nouvelle version', checking: 'Vérification …',
    runAll: 'Tout mettre à jour', runSel: n => `Mettre à jour la sélection (${n})`, running: 'Mise à jour en cours …',
    programs: 'Applications', selectAll: 'Tout sélectionner', colProduct: 'Produit', colCommand: 'Commande', colStatus: 'État',
    colTools: 'Actif · Modifier', addEntry: '+ Ajouter une entrée', editText: 'Modifier en texte', editTextTip: 'Ouvrir la liste dans TextEdit',
    adoptTitle: 'Transférer des applications vers Homebrew', scan: 'Analyser les applications', rescan: 'Analyser à nouveau',
    adoptIntro: 'Trouve les applications de votre dossier Applications installées manuellement et également disponibles sur Homebrew. Une fois transférées, Updater les maintient à jour automatiquement. Les réglages et données des applications sont conservés.',
    colApp: 'Application', colCask: 'Nom Homebrew', colNote: 'Remarque', colAction: 'Action',
    force: 'Si la version diffère, installer la dernière version',
    forceTip: 'Si la version installée ne correspond pas exactement à la version actuelle de Homebrew, la dernière version est installée par-dessus – réglages et données sont conservés.',
    adoptSel: n => `Transférer la sélection (${n})`, adopting: 'Transfert en cours …', hiddenApps: 'Applications masquées',
    schedTitle: 'Exécution automatique', schedOn: 'Mettre à jour automatiquement chaque semaine', schedOnDay: 'le', schedAt: 'à',
    schedClock: '', save: 'Enregistrer', logTitle: 'Journal', openLog: 'Ouvrir le journal complet', closeWin: 'Fermer la fenêtre',
    fDesc: 'Ce que ça fait', phProduct: 'p. ex. Spotify', phDesc: 'p. ex. Streaming musical', templates: 'Modèles :',
    tplAll: 'Tout à la fois', allName: 'Homebrew', allDesc: 'Tous les outils et applications',
    doctor: 'Bilan de santé', doctorTip: 'Vérifie avec « brew doctor » que Homebrew est bien configuré – ne modifie rien',
    doctorRunning: 'Vérification de Homebrew …', doctorToastOk: 'Homebrew est en ordre', doctorToastWarn: n => `Homebrew : ${n} avertissement${n > 1 ? 's' : ''} – voir sous la liste`, doctorOk: 'Bilan de santé : Homebrew est en ordre.',
    doctorWarn: n => `Bilan de santé : Homebrew signale ${n} avertissement${n > 1 ? 's' : ''} – détails dans le journal ci-dessous. Les mises à jour fonctionnent généralement quand même.`,
    nlHint: n => `${n} application${n > 1 ? 's' : ''} Homebrew ${n > 1 ? 'ne figurent' : 'ne figure'} pas individuellement dans votre liste :`,
    nlCatch: 'Elles sont mises à jour par « brew upgrade --cask ».', nlAdd: 'Ajouter individuellement', nlDismiss: 'Ne plus afficher',
    tplCask: 'Application Homebrew', tplFormula: 'Outil en ligne de commande', cancel: 'Annuler', apply: 'Valider',
    dlgAdd: 'Ajouter une entrée', dlgEdit: 'Modifier l’entrée',
    days: ['dimanche', 'lundi', 'mardi', 'mercredi', 'jeudi', 'vendredi', 'samedi'],
    stRunning: 'en cours …', stWaiting: 'en attente', stDone: '✓ terminé', stError: '✗ erreur', stSkipped: 'ignoré',
    stDisabled: 'désactivé', stCurrent: 'à jour', stUpdate: t => `Mise à jour : ${t}`, nUpdates: n => `${n} mise${n > 1 ? 's' : ''} à jour`,
    tipEnabled: 'Actif : inclus dans « Tout mettre à jour » et l’exécution automatique', tipUp: 'Monter', tipDown: 'Descendre',
    tipEdit: 'Modifier', tipDel: 'Supprimer', emptyList: 'La liste est vide.',
    selInfo: (a, d) => `${a} actif${a > 1 ? 's' : ''} · ${d} désactivé${d > 1 ? 's' : ''}`, checkedAt: t => `Vérifié à ${t}`,
    lastRun: (t, r) => `Dernière exécution : ${t} · ${r}`, allOk: n => `${n}/${n} réussies`, nErrors: n => `${n} échec${n > 1 ? 's' : ''}`,
    noRun: 'Aucune mise à jour enregistrée pour l’instant', notSaved: 'Pas encore enregistré.',
    nextOff: 'L’exécution automatique est désactivée.', nextRun: w => `Prochaine exécution automatique : <b>${w}</b>`,
    today: 'aujourd’hui', tomorrow: 'demain', at: 'à', clockSuffix: '', noLog: 'Aucune entrée pour l’instant.',
    bannerRunning: 'Mise à jour en cours – vous pouvez laisser cette fenêtre ouverte. Si nécessaire, une fenêtre demandera votre mot de passe Mac.',
    bannerBusy: 'Une mise à jour est déjà en cours (p. ex. l’exécution automatique). Veuillez réessayer plus tard.',
    bannerSomeFail: (o, b) => `${o} réussie${o > 1 ? 's' : ''}, ${b} en échec – détails dans le journal ci-dessous.`,
    bannerAllOk: n => `Terminé : les ${n} mises à jour ont réussi.`,
    toastUpdates: n => n ? `${n} mise${n > 1 ? 's' : ''} à jour disponible${n > 1 ? 's' : ''}` : 'Tout est à jour', checkFailed: 'Échec de la vérification : ',
    kOk: 'recommandé', kAuto: 'se met à jour seule', kAutoNote: 'Transfert possible, mais généralement inutile.',
    kPkg: 'Paquet d’installation', kPkgNote: 'Sera réinstallée et modifie des composants système – à transférer seulement si vous êtes sûr.',
    kStore: 'App Store', kStoreNote: 'Mise à jour par l’App Store.',
    adRunning: 'transfert …', adIsRunning: '⚠︎ en cours d’exécution – à quitter avant le transfert', hide: 'Masquer',
    hideTip: 'Ne plus proposer', unhide: 'afficher à nouveau', noCandidates: 'Aucune autre application que Homebrew peut reprendre. 🎉',
    notListed: 'Installées avec Homebrew, mais absentes de votre liste :', addToList: 'Ajouter à la liste',
    noFormula: 'Les outils en ligne de commande (<code>brew install …</code>) ne sont pas encore mis à jour.',
    addFormula: 'Ajouter « brew upgrade --formula »', added: 'Ajouté à la liste',
    formulaName: 'Outils Homebrew', formulaDesc: 'Tous les outils en ligne de commande',
    confirmRunning: l => `Veuillez d’abord quitter : ${l}\n\nContinuer quand même ? (Les applications ouvertes seront ignorées.)`,
    confirmPkg: l => `${l} : sera réinstallée à partir d’un paquet d’installation. Continuer ?`,
    bannerAdopting: 'Transfert en cours. Si nécessaire, une fenêtre demandera votre mot de passe Mac.',
    adoptSomeFail: (o, b) => `${o} transférée${o > 1 ? 's' : ''}, ${b} impossible${b > 1 ? 's' : ''} – raisons dans la colonne « Remarque ».`,
    adoptAllOk: n => `Terminé : ${n} application${n > 1 ? 's' : ''} transférée${n > 1 ? 's' : ''} et ajoutée${n > 1 ? 's' : ''} à la liste.`,
    AD_ADOPTED: 'transférée', AD_ALREADY: 'déjà transférée', AD_FORCED: 'dernière version installée',
    AD_RUNNING: 'en cours d’exécution – quittez-la et réessayez', AD_FORCEFAIL: 'échec de l’installation – voir le journal',
    AD_DIFFERS: 'la version installée diffère – réessayez avec « installer la dernière version »',
    confirmDel: p => `Retirer « ${p} » de la liste ?\n(L’application reste installée.)`,
    toastTextEdit: 'Liste ouverte dans TextEdit – rechargez ici après l’enregistrement (⌘R)', toastSched: 'Planification enregistrée',
    offline: 'Connexion au service Updater perdue – reconnexion …',
    offlineErr: 'Pas de connexion au service Updater. Reconnexion en cours – réessayez dans un instant.',
    noConn: 'Pas de connexion', noConnHint: 'Veuillez rouvrir Updater avec l’icône sur votre bureau.', error: 'Erreur',
  },
};
let LANG = 'de';
const T = (k, ...a) => { const v = (I18N[LANG] || I18N.en)[k] ?? I18N.en[k] ?? k; return typeof v === 'function' ? v(...a) : v; };

function applyStatic() {
  document.documentElement.lang = LANG;
  document.querySelectorAll('[data-lang]').forEach(b => b.setAttribute('aria-pressed', b.dataset.lang === LANG));
  document.querySelectorAll('[data-i18n]').forEach(el => { el.textContent = T(el.dataset.i18n); });
  document.querySelectorAll('[data-i18n-title]').forEach(el => { el.title = T(el.dataset.i18nTitle); });
  document.querySelectorAll('[data-i18n-ph]').forEach(el => { el.placeholder = T(el.dataset.i18nPh); });
  const day = $('schDay').value;
  $('schDay').innerHTML = [1, 2, 3, 4, 5, 6, 0].map(d => `<option value="${d}">${T('days')[d]}</option>`).join('');
  if (day) $('schDay').value = day;
  if (scanData) $('btnScan').textContent = T('rescan');
}
function setLang(l) { LANG = I18N[l] ? l : 'en'; applyStatic(); render(); renderAdopt(); setLog(lastLog); showBanner(); }

// ============================================================== basics
const TOKEN = new URLSearchParams(location.search).get('t') || sessionStorage.getItem('updTok') || '';
sessionStorage.setItem('updTok', TOKEN);
history.replaceState(null, '', '/');

let S = { entries: [], schedule: {}, run: {} };
let outdated = null, selected = new Set(), pollTimer = null, schedDirty = false, editIdx = null;
let scanData = null, adSel = new Set(), adoptTimer = null, AD = { status: {}, msg: {} };
function $(id) { return document.getElementById(id); }
const esc = s => String(s ?? '').replace(/[&<>"]/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]));
const appName = a => a.replace(/\.app$/, '');

async function api(path, body) {
  const opt = { headers: { 'X-Token': TOKEN } };
  if (body !== undefined) { opt.method = 'POST'; opt.headers['Content-Type'] = 'application/json'; opt.body = JSON.stringify(body); }
  let r;
  try { r = await fetch(path, opt); }
  catch (e) { offline(); throw new Error(T('offlineErr')); }
  if (isOffline) online();
  const j = await r.json().catch(() => ({}));
  if (!r.ok) throw new Error(j.error || (T('error') + ' ' + r.status));
  return j;
}
let isOffline = false, reconnectTimer = null;
function offline() {
  if (isOffline) return; isOffline = true;
  let b = $('offline');
  if (!b) { b = document.createElement('div'); b.id = 'offline'; document.body.prepend(b); }
  b.className = 'offline'; b.textContent = T('offline');
  reconnectTimer = setInterval(() => fetch('/api/ping', { headers: { 'X-Token': TOKEN } })
    .then(r => { if (r.ok) { online(); load().catch(() => {}); } }).catch(() => {}), 3000);
}
function online() {
  isOffline = false; clearInterval(reconnectTimer); reconnectTimer = null;
  const b = $('offline'); if (b) b.remove();
}
function toast(msg) { const t = $('toast'); t.textContent = msg; t.classList.add('show'); clearTimeout(t._h); t._h = setTimeout(() => t.classList.remove('show'), 2600); }

// --- date and time in the chosen language
const fmtClock = d => d.toLocaleTimeString(LANG, { hour: '2-digit', minute: '2-digit' }) + T('clockSuffix');
const fmtDate = (d, withYear) => d.toLocaleDateString(LANG, withYear ? { day: 'numeric', month: 'numeric', year: 'numeric' } : { weekday: 'long', day: 'numeric', month: 'long' });
function parseLocal(s) { const m = String(s || '').match(/^(\d{4})-(\d\d)-(\d\d)[ T](\d\d):(\d\d)/); return m ? new Date(+m[1], m[2] - 1, +m[3], +m[4], +m[5]) : null; }
function nextText() {
  const n = parseLocal(S.nextRun);
  if (!S.schedule.enabled || !n) return esc(T('nextOff'));
  const now = new Date(), d0 = new Date(now.getFullYear(), now.getMonth(), now.getDate());
  const diff = Math.round((new Date(n.getFullYear(), n.getMonth(), n.getDate()) - d0) / 864e5);
  const day = diff === 0 ? T('today') : diff === 1 ? T('tomorrow') : fmtDate(n);
  return T('nextRun', esc(`${day} ${T('at')} ${fmtClock(n)}`));
}

// --- status per entry, derived from "brew outdated"
function updateInfo(cmd) {
  if (!outdated) return null;
  let m = cmd.match(/^brew upgrade --cask\s+(\S+)\s*$/);
  if (m) { const c = outdated.casks[m[1]]; return c ? { upd: true, text: `${c.installed} → ${c.current}` } : { upd: false }; }
  if (/^brew upgrade(\s+--(formula|cask))?\s*$/.test(cmd)) {
    const own = new Set(S.entries.map(e => (e.cmd.match(/^brew upgrade --cask\s+(\S+)\s*$/) || [])[1]).filter(Boolean));
    const f = /--cask/.test(cmd) ? [] : Object.keys(outdated.formulae);
    const c = /--formula/.test(cmd) ? [] : Object.keys(outdated.casks).filter(t => !/--cask/.test(cmd) || !own.has(t));
    const n = f.length + c.length;
    return n ? { upd: true, count: n, title: [...f, ...c].join(', ') } : { upd: false };
  }
  m = cmd.match(/^brew upgrade(?:\s+--formula)?\s+(\S+)\s*$/);
  if (m) { const f = outdated.formulae[m[1]]; return f ? { upd: true, text: `${f.installed} → ${f.current}` } : { upd: false }; }
  return null;
}
function statusChip(i, e) {
  const rs = (S.run.status || {})[i];
  if (rs === 'running') return `<span class="chip run"><span class="spin"></span>${T('stRunning')}</span>`;
  if (rs === 'waiting') return `<span class="chip run">${T('stWaiting')}</span>`;
  if (rs === 'ok') return `<span class="chip ok">${T('stDone')}</span>`;
  if (rs === 'error') return `<span class="chip err">${T('stError')}</span>`;
  if (rs === 'skipped') return `<span class="chip">${T('stSkipped')}</span>`;
  if (!e.enabled) return `<span class="chip">${T('stDisabled')}</span>`;
  const u = updateInfo(e.cmd);
  if (!u) return '<span class="chip">–</span>';
  return u.upd ? `<span class="chip upd" title="${esc(u.title || '')}">${esc(u.count ? T('nUpdates', u.count) : T('stUpdate', u.text))}</span>` : `<span class="chip ok">${T('stCurrent')}</span>`;
}

function render() {
  const running = !!S.run.running || !!adoptTimer;
  $('rows').innerHTML = S.entries.map((e, i) => `
    <tr class="${e.enabled ? '' : 'off'}">
      <td class="sel"><input type="checkbox" data-sel="${i}" ${selected.has(i) ? 'checked' : ''} ${e.enabled && !running ? '' : 'disabled'}></td>
      <td class="prod"><b>${esc(e.product)}</b><span>${esc(e.desc)}</span></td>
      <td class="cmd"><code>${esc(e.cmd)}</code></td>
      <td class="status">${statusChip(String(i), e)}</td>
      <td class="tools keep">
        <label class="switch" title="${esc(T('tipEnabled'))}"><input type="checkbox" data-en="${i}" ${e.enabled ? 'checked' : ''} ${running ? 'disabled' : ''}><span></span></label>
        <button class="icon" data-up="${i}" title="${T('tipUp')}" ${i === 0 || running ? 'disabled' : ''}>↑</button>
        <button class="icon" data-down="${i}" title="${T('tipDown')}" ${i === S.entries.length - 1 || running ? 'disabled' : ''}>↓</button>
        <button class="icon" data-edit="${i}" title="${T('tipEdit')}" ${running ? 'disabled' : ''}>✎</button>
        <button class="icon" data-del="${i}" title="${T('tipDel')}" ${running ? 'disabled' : ''}>✕</button>
      </td>
    </tr>`).join('') || `<tr><td colspan="5" style="padding:24px;text-align:center;color:var(--muted)">${T('emptyList')}</td></tr>`;

  const active = S.entries.map((e, i) => e.enabled ? i : -1).filter(i => i >= 0);
  const nSel = active.filter(i => selected.has(i)).length;
  $('selAll').checked = active.length > 0 && nSel === active.length;
  $('selAll').indeterminate = nSel > 0 && nSel < active.length;
  $('selAll').disabled = running;
  $('btnRunSel').textContent = running ? T('running') : T('runSel', nSel);
  $('btnRunSel').disabled = running || !nSel;
  $('btnRunAll').disabled = running || !active.length;
  $('btnCheck').disabled = running;
  $('btnAdd').disabled = $('btnEditConf').disabled = running;
  $('btnDoctor').disabled = running || !!doctorTimer;
  $('btnDoctor').textContent = doctorTimer ? T('doctorRunning') : T('doctor');
  renderNl();
  $('selInfo').textContent = T('selInfo', active.length, S.entries.length - active.length);
  $('checked').textContent = outdated ? T('checkedAt', fmtClock(new Date(outdated.checked * 1000))) : '';

  const lr = S.lastRun, lt = lr && parseLocal(lr.time);
  $('lastrun').textContent = lr && lt ? T('lastRun', `${fmtDate(lt, true)}, ${fmtClock(lt)}`, lr.fail ? T('nErrors', lr.fail) : T('allOk', lr.ok)) : T('noRun');

  if (!schedDirty) {
    const s = S.schedule;
    $('schOn').checked = !!s.enabled;
    $('schDay').value = String(s.weekday ?? 1);
    $('schTime').value = `${String(s.hour ?? 10).padStart(2, '0')}:${String(s.minute ?? 0).padStart(2, '0')}`;
    $('btnSched').disabled = true;
  }
  $('schDay').disabled = $('schTime').disabled = !$('schOn').checked;
  $('next').innerHTML = schedDirty ? esc(T('notSaved')) : nextText();
}

async function load() {
  S = await api('/api/state');
  if (!load.done) { S.entries.forEach((e, i) => e.enabled && selected.add(i)); load.done = true; LANG = S.lang || LANG; applyStatic(); }
  render();
  if (S.run.running) startPolling(); else showLog();
}
async function showLog() { try { const r = await api('/api/log'); setLog(r.log); } catch (e) {} }
let lastLog = '';
function setLog(text) {
  lastLog = text || '';
  const pre = $('log');
  const atBottom = pre.scrollTop + pre.clientHeight >= pre.scrollHeight - 30;
  pre.textContent = (text || '').trim() || T('noLog');
  if (atBottom) pre.scrollTop = pre.scrollHeight;
}
async function saveEntries(entries) {
  try { S = await api('/api/entries', { entries }); render(); }
  catch (e) { alert(e.message); load(); }
}

// --- banner below the list (kept as key + args so it follows the language)
let lastBanner = null;
function runBanner(cls, key, ...args) { lastBanner = cls ? [cls, key, args] : null; showBanner(); }
function showBanner() {
  $('runBanner').innerHTML = lastBanner ? `<div class="banner ${lastBanner[0]}">${T(lastBanner[1], ...lastBanner[2])}</div>` : '';
}

// --- run updates
async function run(ids) {
  try {
    await api('/api/run', { ids });
    S.run = { running: true, status: Object.fromEntries(ids.map(i => [String(i), 'waiting'])) };
    runBanner('info', 'bannerRunning');
    render(); startPolling();
  } catch (e) { alert(e.message); }
}
function startPolling() {
  clearInterval(pollTimer);
  pollTimer = setInterval(async () => {
    try {
      const r = await api('/api/run');
      S.run = r; setLog(r.log); render();
      if (!r.running) {
        clearInterval(pollTimer); pollTimer = null;
        const vals = Object.values(r.status || {});
        const ok = vals.filter(v => v === 'ok').length, bad = vals.filter(v => v === 'error').length;
        if (r.message === 'busy') runBanner('err', 'bannerBusy');
        else if (bad) runBanner('err', 'bannerSomeFail', ok, bad);
        else runBanner('ok', 'bannerAllOk', ok);
        const st = await api('/api/state'); S.lastRun = st.lastRun; S.run = r; render();
        if (outdated) checkOutdated(true);
      }
    } catch (e) {}
  }, 1000);
}
async function checkOutdated(quiet) {
  const b = $('btnCheck'); b.disabled = true; b.textContent = T('checking');
  try { outdated = await api('/api/outdated'); S.run.status = {}; render();
        const n = Object.keys(outdated.casks).length + Object.keys(outdated.formulae).length;
        if (!quiet) toast(T('toastUpdates', n)); }
  catch (e) { if (!quiet) alert(T('checkFailed') + e.message); }
  b.textContent = T('check'); render();
}

// --- installed Homebrew apps without an entry of their own
function renderNl() {
  const nl = (outdated && outdated.notListed) || [], busy = !!S.run.running || !!adoptTimer;
  if (!nl.length) { $('nlBanner').innerHTML = ''; return; }
  const catchAll = S.entries.some(e => e.enabled && /^brew upgrade(\s+--cask)?\s*$/.test(e.cmd));
  $('nlBanner').innerHTML = `<div class="nl"><span>${esc(T('nlHint', nl.length))}
      ${nl.map(x => `<code title="${esc(x.desc)}">${esc(x.name || x.token)}</code>`).join(' ')}
      ${catchAll ? `<br><span class="muted">${esc(T('nlCatch'))}</span>` : ''}</span>
      <button id="btnNlAdd" ${busy ? 'disabled' : ''}>${T('nlAdd')}</button>
      <button id="btnNlDismiss" class="icon">${T('nlDismiss')}</button></div>`;
}
$('nlBanner').addEventListener('click', async e => {
  const nl = (outdated && outdated.notListed) || [];
  if (e.target.id === 'btnNlAdd') {
    try { S = await api('/api/addentries', { items: nl }); outdated.notListed = [];
          S.entries.forEach((x, i) => x.enabled && selected.add(i)); render(); toast(T('added')); }
    catch (x) { alert(x.message); }
  }
  if (e.target.id === 'btnNlDismiss') {
    try { await api('/api/nldismiss', { tokens: nl.map(x => x.token) }); outdated.notListed = []; render(); }
    catch (x) { alert(x.message); }
  }
});

// --- health check (brew doctor)
let doctorTimer = null;
$('btnDoctor').onclick = async () => {
  try { await api('/api/doctor', {}); } catch (e) { alert(e.message); return; }
  runBanner('info', 'doctorRunning');
  doctorTimer = setInterval(async () => {
    try {
      const r = await api('/api/doctor');
      if (r.running) return;
      clearInterval(doctorTimer); doctorTimer = null;
      if (r.warnings) runBanner('warn', 'doctorWarn', r.warnings); else runBanner('ok', 'doctorOk');
      toast(r.warnings ? T('doctorToastWarn', r.warnings) : T('doctorToastOk'));
      showLog(); render();
    } catch (e) {}
  }, 1000);
  render();
};

// --- move apps to Homebrew
const KIND = { ok: ['ok', 'kOk', ''], auto: ['', 'kAuto', 'kAutoNote'], pkg: ['upd', 'kPkg', 'kPkgNote'], appstore: ['', 'kStore', 'kStoreNote'] };
async function doScan() {
  const b = $('btnScan'); b.disabled = true; b.textContent = T('checking');
  try {
    scanData = await api('/api/scan');
    adSel = new Set(scanData.candidates.filter(c => c.kind === 'ok' && !c.ignored && !c.running).map(c => c.token));
    AD = { status: {}, msg: {} };
    $('adoptBody').hidden = false; $('adoptBanner').innerHTML = '';
    renderAdopt();
  } catch (e) { alert(T('checkFailed') + e.message); }
  b.disabled = false; b.textContent = scanData ? T('rescan') : T('scan');
}
function adChip(c) {
  const st = AD.status[c.token], m = AD.msg[c.token] ? T('AD_' + AD.msg[c.token]) : '';
  if (st === 'running') return `<span class="chip run"><span class="spin"></span>${T('adRunning')}</span>`;
  if (st === 'waiting') return `<span class="chip run">${T('stWaiting')}</span>`;
  if (st === 'ok') return `<span class="chip ok">✓ ${esc(m || T('AD_ADOPTED'))}</span>`;
  if (st === 'error') return `<span class="chip err">${T('stError')}</span><span class="note">${esc(m)}</span>`;
  const [cls, label, note] = KIND[c.kind];
  return `<span class="chip ${cls}">${T(label)}</span>` + (c.running ? `<span class="note">${T('adIsRunning')}</span>`
    : note ? `<span class="note">${T(note)}</span>` : '');
}
function renderAdopt() {
  if (!scanData) return;
  const busy = !!(adoptTimer || S.run.running);
  const vis = scanData.candidates.filter(c => !c.ignored);
  const ign = scanData.candidates.filter(c => c.ignored);
  $('adRows').innerHTML = vis.map(c => `
    <tr class="${c.kind === 'appstore' ? 'off' : ''}">
      <td class="sel"><input type="checkbox" data-ad="${esc(c.token)}" ${adSel.has(c.token) ? 'checked' : ''} ${c.kind === 'appstore' || busy || AD.status[c.token] === 'ok' ? 'disabled' : ''}></td>
      <td class="prod"><b>${esc(appName(c.app))}</b><span>${esc(c.desc)}</span></td>
      <td class="cmd"><code>${esc(c.token)}</code></td>
      <td class="status keep">${adChip(c)}</td>
      <td class="tools keep">${c.kind === 'appstore' || AD.status[c.token] === 'ok' ? '' :
        `<button class="icon" data-ign="${esc(c.token)}" title="${esc(T('hideTip'))}" ${busy ? 'disabled' : ''}>${T('hide')}</button>`}</td>
    </tr>`).join('') || `<tr><td colspan="5" style="padding:20px;text-align:center;color:var(--muted)">${T('noCandidates')}</td></tr>`;
  const selectable = vis.filter(c => c.kind !== 'appstore' && AD.status[c.token] !== 'ok');
  const n = selectable.filter(c => adSel.has(c.token)).length;
  $('adSelAll').checked = n > 0 && n === selectable.length;
  $('adSelAll').indeterminate = n > 0 && n < selectable.length;
  $('adSelAll').disabled = busy || !selectable.length;
  $('btnAdopt').disabled = busy || !n;
  $('btnAdopt').textContent = adoptTimer ? T('adopting') : T('adoptSel', n);
  $('btnScan').disabled = busy;

  const nl = scanData.notListed;
  let h = '';
  if (nl.length) h += `<div class="nl"><span>${T('notListed')}
      ${nl.map(x => `<code title="${esc(x.desc)}">${esc(x.name || x.token)}</code>`).join(' ')}</span>
      <button id="btnAddNl" ${busy ? 'disabled' : ''}>${T('addToList')}</button></div>`;
  if (!scanData.formulaListed) h += `<div class="nl"><span>${T('noFormula')}</span>
      <button id="btnAddFormula" ${busy ? 'disabled' : ''}>${T('addFormula')}</button></div>`;
  $('notListed').innerHTML = h;
  $('ignoredBox').hidden = !ign.length;
  $('ignoredList').innerHTML = ign.map(c => `<div class="ig"><span>${esc(appName(c.app))} <code>${esc(c.token)}</code></span>
      <button class="icon" data-unign="${esc(c.token)}">${T('unhide')}</button></div>`).join('');
}
$('btnScan').onclick = doScan;
$('adRows').addEventListener('change', e => {
  const t = e.target.dataset.ad; if (t === undefined) return;
  e.target.checked ? adSel.add(t) : adSel.delete(t); renderAdopt();
});
$('adSelAll').addEventListener('change', e => {
  scanData.candidates.filter(c => !c.ignored && c.kind !== 'appstore' && AD.status[c.token] !== 'ok')
    .forEach(c => e.target.checked ? adSel.add(c.token) : adSel.delete(c.token));
  renderAdopt();
});
$('adoptCard').addEventListener('click', async e => {
  const ig = e.target.dataset.ign, un = e.target.dataset.unign;
  if (ig || un) {
    await api('/api/ignore', { token: ig || un, ignore: !!ig }).catch(x => alert(x.message));
    scanData.candidates.forEach(c => { if (c.token === (ig || un)) c.ignored = !!ig; });
    adSel.delete(ig); renderAdopt();
  }
  if (e.target.id === 'btnAddNl') {
    try { S = await api('/api/addentries', { items: scanData.notListed }); scanData.notListed = [];
          S.entries.forEach((x, i) => x.enabled && selected.add(i)); render(); renderAdopt(); toast(T('added')); }
    catch (x) { alert(x.message); }
  }
  if (e.target.id === 'btnAddFormula') {
    try { S = await api('/api/addentries', { items: [{ name: T('formulaName'), desc: T('formulaDesc'), cmd: 'brew upgrade --formula' }] });
          scanData.formulaListed = true; S.entries.forEach((x, i) => x.enabled && selected.add(i)); render(); renderAdopt(); toast(T('added')); }
    catch (x) { alert(x.message); }
  }
});
$('btnAdopt').onclick = async () => {
  const items = scanData.candidates.filter(c => adSel.has(c.token) && !c.ignored && c.kind !== 'appstore' && AD.status[c.token] !== 'ok');
  const running = items.filter(c => c.running).map(c => appName(c.app));
  if (running.length && !confirm(T('confirmRunning', running.join(', ')))) return;
  const pk = items.filter(c => c.kind === 'pkg').map(c => appName(c.app));
  if (pk.length && !confirm(T('confirmPkg', pk.join(', ')))) return;
  try {
    await api('/api/adopt', { items: items.map(c => ({ token: c.token, app: c.app, name: appName(c.app), desc: c.desc })),
                              force: $('adForce').checked });
    AD = { status: Object.fromEntries(items.map(c => [c.token, 'waiting'])), msg: {} };
    $('adoptBanner').innerHTML = `<div class="banner info">${T('bannerAdopting')}</div>`;
    adoptTimer = setInterval(pollAdopt, 1000); renderAdopt(); render();
  } catch (e) { alert(e.message); }
};
async function pollAdopt() {
  try {
    const r = await api('/api/adopt');
    AD = r; setLog(r.log); renderAdopt();
    if (!r.running) {
      clearInterval(adoptTimer); adoptTimer = null;
      const v = Object.values(r.status), ok = v.filter(x => x === 'ok').length, bad = v.filter(x => x === 'error').length;
      $('adoptBanner').innerHTML = bad ? `<div class="banner err">${T('adoptSomeFail', ok, bad)}</div>`
        : `<div class="banner ok">${T('adoptAllOk', ok)}</div>`;
      const st = await api('/api/state'); S = st; S.entries.forEach((x, i) => x.enabled && selected.add(i));
      render(); renderAdopt();
    }
  } catch (e) {}
}

// --- events
$('lang').addEventListener('click', async e => {
  const b = e.target.closest('[data-lang]'); if (!b || b.dataset.lang === LANG) return;
  setLang(b.dataset.lang);
  try { await api('/api/settings', { lang: LANG }); } catch (x) { alert(x.message); }
});
$('rows').addEventListener('click', e => {
  const t = e.target.closest('[data-up],[data-down],[data-edit],[data-del]'); if (!t) return;
  const list = S.entries.map(x => ({ ...x }));
  if (t.dataset.up) { const i = +t.dataset.up; [list[i - 1], list[i]] = [list[i], list[i - 1]]; swapSel(i, i - 1); saveEntries(list); }
  if (t.dataset.down) { const i = +t.dataset.down; [list[i + 1], list[i]] = [list[i], list[i + 1]]; swapSel(i, i + 1); saveEntries(list); }
  if (t.dataset.edit) openDialog(+t.dataset.edit);
  if (t.dataset.del) { const i = +t.dataset.del;
    if (confirm(T('confirmDel', list[i].product))) {
      list.splice(i, 1); selected = new Set([...selected].filter(x => x !== i).map(x => x > i ? x - 1 : x)); saveEntries(list); } }
});
function swapSel(a, b) { const A = selected.has(a), B = selected.has(b); selected.delete(a); selected.delete(b); if (A) selected.add(b); if (B) selected.add(a); }
$('rows').addEventListener('change', e => {
  const t = e.target;
  if (t.dataset.sel !== undefined) { t.checked ? selected.add(+t.dataset.sel) : selected.delete(+t.dataset.sel); render(); }
  if (t.dataset.en !== undefined) { const i = +t.dataset.en; const list = S.entries.map(x => ({ ...x }));
    list[i].enabled = t.checked; t.checked ? selected.add(i) : selected.delete(i); saveEntries(list); }
});
$('selAll').addEventListener('change', e => {
  S.entries.forEach((x, i) => x.enabled && (e.target.checked ? selected.add(i) : selected.delete(i))); render();
});
$('btnRunSel').onclick = () => run(S.entries.map((e, i) => i).filter(i => S.entries[i].enabled && selected.has(i)));
$('btnRunAll').onclick = () => run(S.entries.map((e, i) => e.enabled ? i : -1).filter(i => i >= 0));
$('btnCheck').onclick = () => checkOutdated(false);
$('btnLog').onclick = () => api('/api/openlog', {}).catch(e => alert(e.message));
$('btnEditConf').onclick = () => { api('/api/editconf', {}).then(() => toast(T('toastTextEdit'))); };
$('btnQuit').onclick = () => window.close();

// schedule
['schOn', 'schDay', 'schTime'].forEach(id => $(id).addEventListener('input', () => { schedDirty = true; $('btnSched').disabled = false; render(); }));
$('btnSched').onclick = async () => {
  const [h, m] = ($('schTime').value || '10:00').split(':').map(Number);
  try {
    S = await api('/api/schedule', { enabled: $('schOn').checked, weekday: +$('schDay').value, hour: h, minute: m });
    schedDirty = false; render(); toast(T('toastSched'));
  } catch (e) { alert(e.message); }
};

// entry dialog
function openDialog(i) {
  editIdx = i; const e = i == null ? { product: '', desc: '', cmd: '' } : S.entries[i];
  $('dlgTitle').textContent = i == null ? T('dlgAdd') : T('dlgEdit');
  $('fProd').value = e.product; $('fDesc').value = e.desc; $('fCmd').value = e.cmd;
  $('dlg').showModal(); $('fProd').focus();
}
$('btnAdd').onclick = () => openDialog(null);
$('dlgCancel').onclick = () => $('dlg').close();
document.querySelectorAll('[data-t]').forEach(a => a.onclick = () => {
  const name = ($('fProd').value || 'name').toLowerCase().trim().replace(/\s+/g, '-');
  if (a.dataset.t === 'all') {
    if (!$('fProd').value.trim()) $('fProd').value = T('allName');
    if (!$('fDesc').value.trim()) $('fDesc').value = T('allDesc');
  }
  $('fCmd').value = { cask: `brew upgrade --cask ${name}`, formula: `brew upgrade ${name}`, all: 'brew upgrade', mas: 'mas upgrade' }[a.dataset.t];
  $('fCmd').focus();
});
$('dlgForm').addEventListener('submit', ev => {
  const e = { product: $('fProd').value.trim(), desc: $('fDesc').value.trim(), cmd: $('fCmd').value.trim(), enabled: true };
  if (!e.product || !e.cmd) { ev.preventDefault(); return; }
  const list = S.entries.map(x => ({ ...x }));
  if (editIdx == null) { list.push(e); selected.add(list.length - 1); }
  else { e.enabled = list[editIdx].enabled; list[editIdx] = e; }
  saveEntries(list);
});

// check the connection regularly (e.g. after sleep)
setInterval(() => { if (!pollTimer && !isOffline) api('/api/ping').catch(() => {}); }, 30000);
window.addEventListener('focus', () => { if (!pollTimer && !schedDirty) load().catch(() => {}); });

LANG = (navigator.language || 'en').slice(0, 2); if (!I18N[LANG]) LANG = 'en';
applyStatic();
load().catch(e => { document.body.innerHTML = `<div class="bye"><h2>${T('noConn')}</h2>${esc(e.message)}<br>${T('noConnHint')}</div>`; });
</script>
</body>
</html>
__INDEX_HTML__
cat > "$UPD_DIR/gui/icon.b64" <<'__ICON__'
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
__ICON__

chmod +x "$UPD_DIR/updater.sh" "$UPD_DIR/askpass.sh" "$UPD_DIR/adopt.sh"
"$PY" "$UPD_DIR/gui/gui.py" --set-lang "$UPD_LANG"
"$PY" "$UPD_DIR/gui/gui.py" --migrate

# ------------------------------------------------------------------ Updater.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cat > "$APP/Contents/Info.plist" <<'__INFO__'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key>               <string>Updater</string>
  <key>CFBundleDisplayName</key>        <string>Updater</string>
  <key>CFBundleIdentifier</key>         <string>de.local.updater.app</string>
  <key>CFBundleVersion</key>            <string>2.0</string>
  <key>CFBundleShortVersionString</key> <string>2.0</string>
  <key>CFBundlePackageType</key>        <string>APPL</string>
  <key>CFBundleExecutable</key>         <string>Updater</string>
  <key>CFBundleIconFile</key>           <string>AppIcon</string>
  <key>LSMinimumSystemVersion</key>     <string>11.0</string>
</dict>
</plist>
__INFO__

cat > "$APP/Contents/MacOS/Updater" <<__LAUNCHER__
#!/bin/bash
# Starts the Updater service if needed and opens the window.
__LAUNCHER__
cat >> "$APP/Contents/MacOS/Updater" <<'__LAUNCHER__'
UPD="$HOME/Updater"; STATE="$UPD/.gui"

open_window() {
  local url="$1" b
  for b in "Google Chrome" "Brave Browser"; do
    if [ -d "/Applications/$b.app" ]; then
      open -na "$b" --args --app="$url" --window-size=1240,880 && return
    fi
  done
  open "$url"
}

ping() {
  [ -s "$STATE" ] || return 1
  read -r port token < "$STATE"
  curl -fs -m 2 -H "X-Token: $token" "http://127.0.0.1:$port/api/ping" >/dev/null 2>&1
}

if ! ping; then
  # (re)start the background service
  launchctl kickstart -k "gui/$(id -u)/de.local.updater.gui" >/dev/null 2>&1 \
    || launchctl bootstrap "gui/$(id -u)" "$HOME/Library/LaunchAgents/de.local.updater.gui.plist" >/dev/null 2>&1
  for i in $(seq 1 50); do sleep 0.2; ping && break; done
fi
if ! ping; then
  L="$(sed -n 's/.*"lang"[[:space:]]*:[[:space:]]*"\([a-z]*\)".*/\1/p' "$UPD/settings.json" 2>/dev/null)"
  case "$L" in
    de) MSG="Das Fenster konnte nicht geöffnet werden. Details: ~/Library/Logs/Updater-gui.log" ;;
    fr) MSG="La fenêtre n’a pas pu être ouverte. Détails : ~/Library/Logs/Updater-gui.log" ;;
    *)  MSG="The window could not be opened. Details: ~/Library/Logs/Updater-gui.log" ;;
  esac
  osascript -e 'on run argv' -e 'display alert "Updater" message (item 1 of argv)' -e 'end run' "$MSG" >/dev/null 2>&1
  exit 1
fi
open_window "http://127.0.0.1:$port/?t=$token"
__LAUNCHER__
chmod +x "$APP/Contents/MacOS/Updater"

# create the app icon
ICONSET="$(mktemp -d)/AppIcon.iconset"
mkdir -p "$ICONSET"
if base64 -D -i "$UPD_DIR/gui/icon.b64" -o "$UPD_DIR/gui/icon.png" 2>/dev/null \
   || base64 --decode < "$UPD_DIR/gui/icon.b64" > "$UPD_DIR/gui/icon.png" 2>/dev/null; then
  for s in 16 32 128 256 512; do
    sips -z $s $s "$UPD_DIR/gui/icon.png" --out "$ICONSET/icon_${s}x${s}.png" >/dev/null 2>&1 || true
    [ $s -lt 512 ] && sips -z $((s*2)) $((s*2)) "$UPD_DIR/gui/icon.png" --out "$ICONSET/icon_${s}x${s}@2x.png" >/dev/null 2>&1 || true
  done
  iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns" >/dev/null 2>&1 \
    || m noicon
fi
rm -rf "$(dirname "$ICONSET")" "$UPD_DIR/gui/icon.b64"
/usr/bin/xattr -cr "$APP" >/dev/null 2>&1 || true
touch "$APP"
m app "$APP"

# desktop shortcut
ln -sfn "$APP" "$LINK"
m link

# ------------------------------------------- background service for the window
cat > "$GUI_PLIST" <<__GUIPLIST__
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key>             <string>$GUI_LABEL</string>
  <key>ProgramArguments</key>
  <array>
    <string>$PY</string>
    <string>$UPD_DIR/gui/gui.py</string>
  </array>
  <key>RunAtLoad</key>         <true/>
  <key>KeepAlive</key>         <true/>
  <key>ProcessType</key>       <string>Background</string>
  <key>StandardOutPath</key>   <string>$HOME/Library/Logs/Updater-gui.log</string>
  <key>StandardErrorPath</key> <string>$HOME/Library/Logs/Updater-gui.log</string>
</dict>
</plist>
__GUIPLIST__
for i in 1 2 3 4 5; do
  launchctl bootstrap "gui/$(id -u)" "$GUI_PLIST" 2>/dev/null && break
  sleep 0.5
done
m service

# ---------------------------------------------------------------- weekly run
# keep an existing schedule; on first install: Monday 10:00
if [ ! -f "$UPD_DIR/schedule.json" ] && [ ! -f "$PLIST" ]; then
  echo '{"enabled": true, "weekday": 1, "hour": 10, "minute": 0}' > "$UPD_DIR/schedule.json"
fi
"$PY" "$UPD_DIR/gui/gui.py" --install-schedule

echo
m done
