#!/bin/bash
# =============================================================================
#  Updater für macOS – Installation (Version 2 mit grafischer Oberfläche)
#
#  Installiert bzw. aktualisiert:
#    ~/Updater/updates.conf          Deine Update-Liste (bleibt bei Neuinstallation erhalten)
#    ~/Updater/updater.sh            Führt die Liste aus (auch für den wöchentlichen Lauf)
#    ~/Updater/askpass.sh            Passwort-Dialog, falls ein Update Admin-Rechte braucht
#    ~/Updater/adopt.sh              Übergibt vorhandene Programme an Homebrew
#    ~/Updater/gui/                  Grafische Oberfläche
#    ~/Applications/Updater.app      Startet die Oberfläche
#    ~/Desktop/Updater               Verknüpfung auf dem Schreibtisch
#    ~/Library/LaunchAgents/de.local.updater.plist      Wöchentlicher automatischer Lauf
#    ~/Library/LaunchAgents/de.local.updater.gui.plist  Hintergrunddienst der Oberfläche
#
#  Aufruf:
#    bash install.sh              installieren / aktualisieren
#    bash install.sh --uninstall  wieder entfernen (deine Liste bleibt erhalten)
# =============================================================================
set -e

UPD_DIR="$HOME/Updater"
APP="$HOME/Applications/Updater.app"
LINK="$HOME/Desktop/Updater"
LABEL="de.local.updater"
PLIST="$HOME/Library/LaunchAgents/$LABEL.plist"
GUI_LABEL="de.local.updater.gui"
GUI_PLIST="$HOME/Library/LaunchAgents/$GUI_LABEL.plist"

if [ "$(uname -s)" != "Darwin" ]; then
  echo "Dieses Skript ist für macOS gedacht." >&2
  exit 1
fi

# Laufende Oberfläche beenden (falls offen)
stop_gui() {
  launchctl bootout "gui/$(id -u)/$GUI_LABEL" 2>/dev/null || true
  if [ -f "$UPD_DIR/.gui" ]; then
    read -r port token < "$UPD_DIR/.gui" || true
    curl -s -m 3 -X POST -H "X-Token: $token" -H "Content-Type: application/json" -d '{}' \
      "http://127.0.0.1:$port/api/quit" >/dev/null 2>&1 || true
    rm -f "$UPD_DIR/.gui"
  fi
}

# ---------------------------------------------------------------- Deinstallation
if [ "${1:-}" = "--uninstall" ]; then
  stop_gui
  launchctl bootout "gui/$(id -u)/$LABEL" 2>/dev/null || true
  rm -f  "$PLIST" "$GUI_PLIST" "$LINK" "$UPD_DIR/schedule.json" "$UPD_DIR/.gui-token"
  rm -rf "$APP" "$UPD_DIR/gui"
  rm -f  "$UPD_DIR/updater.sh" "$UPD_DIR/askpass.sh" "$UPD_DIR/adopt.sh"
  echo "Updater entfernt."
  echo "Deine Liste liegt weiterhin unter $UPD_DIR/updates.conf (bei Bedarf selbst löschen)."
  exit 0
fi

# Python 3 finden (kommt mit den Command Line Tools, die Homebrew voraussetzt)
PY=""
for c in /usr/bin/python3 /opt/homebrew/bin/python3 /usr/local/bin/python3; do
  if [ -x "$c" ] && "$c" -c 'import http.server, plistlib' >/dev/null 2>&1; then PY="$c"; break; fi
done
if [ -z "$PY" ]; then
  echo "Python 3 wurde nicht gefunden. Bitte zuerst ausführen:  xcode-select --install" >&2
  exit 1
fi

stop_gui
mkdir -p "$UPD_DIR/gui" "$HOME/Applications" "$HOME/Library/LaunchAgents" "$HOME/Library/Logs"

# ------------------------------------------------------------------- Update-Liste
if [ ! -f "$UPD_DIR/updates.conf" ]; then
cat > "$UPD_DIR/updates.conf" <<'__CONF__'
# =====================================================================
#  Updater – deine Update-Liste (auch über die Oberfläche bearbeitbar)
#  Format pro Zeile:   Produkt | Was es macht | Befehl
#  Zeilen, die mit # beginnen, sind deaktiviert.
# =====================================================================

Homebrew            | Paketlisten von Homebrew aktualisieren    | brew update
Homebrew-Programme  | Alle Kommandozeilen-Programme             | brew upgrade --formula
Homebrew            | Alte Versionen und Downloads aufräumen    | brew cleanup
__CONF__
  echo "Neue Update-Liste angelegt: $UPD_DIR/updates.conf"
  echo "Tipp: In der Oberfläche unter „Programme zu Homebrew überführen“ deine Apps hinzufügen."
else
  echo "Deine Update-Liste bleibt erhalten: $UPD_DIR/updates.conf"
fi
