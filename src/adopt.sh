#!/bin/bash
# Übergibt installierte Apps an Homebrew (wird von der Oberfläche aufgerufen).
#   adopt.sh "<cask>:<force 0|1>:<App-Name.app>" …
# Ausgabe pro App:  ▶ <cask>   und danach   ✓ <cask> <Text>   oder   ✗ <cask> <Text>

export PATH="/opt/homebrew/bin:/opt/homebrew/sbin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"
export SUDO_ASKPASS="$HOME/Updater/askpass.sh"
export HOMEBREW_NO_ENV_HINTS=1 HOMEBREW_NO_AUTO_UPDATE=1
LOG="$HOME/Library/Logs/Updater.log"
log() { printf '%s  %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$*" >> "$LOG"; }

is_running() { # läuft die App gerade?
  [ -n "$1" ] || return 1
  local procs; procs="$(ps -axo command=)"
  case "$procs" in *"/$1/Contents/MacOS/"*) return 0 ;; *) return 1 ;; esac
}

log "===== Übernahme nach Homebrew ====="
for spec in "$@"; do
  token="${spec%%:*}"; rest="${spec#*:}"; force="${rest%%:*}"; app="${rest#*:}"
  echo "▶ $token"
  log "--- $token ($app)"
  if brew list --cask "$token" >/dev/null 2>&1; then
    echo "✓ $token war bereits übernommen"; log "bereits übernommen"; continue
  fi
  if is_running "$app"; then
    echo "✗ $token läuft gerade – bitte ${app%.app} beenden und erneut versuchen"; log "läuft – übersprungen"; continue
  fi
  if UPDATER_CURRENT="${app%.app}" brew install --cask --adopt "$token" </dev/null >>"$LOG" 2>&1; then
    echo "✓ $token übernommen"; log "OK (adopt)"; continue
  fi
  if [ "$force" = "1" ]; then
    if UPDATER_CURRENT="${app%.app}" brew install --cask --force "$token" </dev/null >>"$LOG" 2>&1; then
      echo "✓ $token neueste Version installiert"; log "OK (force)"
    else
      echo "✗ $token Installation fehlgeschlagen – Details im Protokoll"; log "FEHLER (force)"
    fi
  else
    echo "✗ $token installierte Version weicht ab – mit „neueste Version installieren“ erneut versuchen"; log "FEHLER (adopt)"
  fi
done
log "===== Übernahme beendet ====="
