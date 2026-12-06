#!/bin/bash
# Builds install.sh from the files in src/ (everything in one file to share).
set -e
cd "$(dirname "$0")"
ICON="${ICON:-assets/icon.png}"
OUT=install.sh

emit() { # emit <zieldatei-ausdruck> <quelldatei> <delimiter>
  printf 'cat > %s <<'"'"'%s'"'"'\n' "$1" "$3"
  cat "$2"
  printf '%s\n' "$3"
}

{
cat src/install-head.sh
echo
echo '# ---------------------------------------------------------------- program files'
emit '"$UPD_DIR/updater.sh"' src/updater.sh __UPDATER_SH__
emit '"$UPD_DIR/askpass.sh"' src/askpass.sh __ASKPASS_SH__
emit '"$UPD_DIR/adopt.sh"' src/adopt.sh __ADOPT_SH__
emit '"$UPD_DIR/gui/gui.py"' src/gui.py __GUI_PY__
emit '"$UPD_DIR/gui/index.html"' src/index.html __INDEX_HTML__
echo 'cat > "$UPD_DIR/gui/icon.b64" <<'"'"'__ICON__'"'"
base64 -w 76 "$ICON"
echo '__ICON__'
echo
cat src/install-tail.sh
} > "$OUT"
chmod +x "$OUT"
bash -n "$OUT"
echo "built: $OUT ($(wc -c < "$OUT") bytes)"
