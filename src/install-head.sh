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
