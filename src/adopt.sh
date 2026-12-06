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
