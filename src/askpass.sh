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
