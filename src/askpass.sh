#!/bin/bash
# Wird von sudo aufgerufen, wenn ein Update Administratorrechte braucht.
osascript -e 'on run argv' -e 'activate' \
  -e 'text returned of (display dialog (item 1 of argv) with title "Updater" default answer "" with hidden answer with icon caution buttons {"Abbrechen", "OK"} default button "OK" cancel button "Abbrechen")' \
  -e 'end run' "„${UPDATER_CURRENT:-Update}“ braucht Administratorrechte.

Bitte gib dein Mac-Passwort ein:"
