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
      open -na "$b" --args --app="$url" --window-size=1120,860 && return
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
