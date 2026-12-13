<p align="center">
  <img src="assets/icon.png" width="112" alt="Updater-Symbol">
</p>

<h1 align="center">Updater für macOS</h1>

<p align="center">
  <b>Alle Mac-Programme mit einem Klick aktuell halten – oder ganz automatisch jede Woche.</b><br>
  Ein schlankes Fenster für Homebrew, das auch von Hand installierte Apps findet und übernimmt.
</p>

<p align="center">
  <a href="README.md">English</a> · <b>Deutsch</b> · <a href="README.fr.md">Français</a>
</p>

<p align="center">
  <a href="#installation">Installation</a> ·
  <a href="#funktionen">Funktionen</a> ·
  <a href="#so-funktioniert-es">So funktioniert es</a> ·
  <a href="#datenschutz--sicherheit">Datenschutz</a> ·
  <a href="#häufige-fragen">FAQ</a>
</p>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="assets/screenshot-de-dark.png">
    <img src="assets/screenshot-de-light.png" width="820" alt="Bildschirmfoto des Updater-Fensters">
  </picture>
</p>

---

## Warum?

Auf fast jedem Mac sammeln sich Programme aus allen möglichen Quellen: heruntergeladene DMGs, Homebrew, der App Store.
Einige aktualisieren sich selbst, andere nie. Wer alles aktuell halten will, klickt sich durch ein Dutzend Update-Dialoge
– oder tippt Homebrew-Befehle ins Terminal.

**Updater** fasst das zusammen:

- 📋 **Eine Liste** aller Updates – mit Produkt, Beschreibung und dem Befehl, der ausgeführt wird. Keine Magie, alles nachvollziehbar.
- 🔍 **Findet von Hand installierte Apps**, die es auch bei Homebrew gibt, und übernimmt sie mit einem Klick – Einstellungen und Daten bleiben erhalten.
- ⏰ **Läuft automatisch** jede Woche an einem Tag und zu einer Uhrzeit deiner Wahl.
- 🌍 **Spricht deine Sprache**: Deutsch, Englisch und Französisch – jederzeit im Fenster umschaltbar.
- 🍎 **Native Mac-Bausteine**: Mitteilungen, Passwortdialog, Symbol auf dem Schreibtisch, Hell- und Dunkelmodus.
- 🔒 **Datenschutz eingebaut**: kein Konto, keine Telemetrie, keine Cloud. Nichts verlässt deinen Mac außer den Downloads von Homebrew selbst.
- 🪶 **Keine Abhängigkeiten**: nur Bash und das Python, das mit den Command Line Tools ohnehin auf dem Mac ist. Kein Electron, kein Node.

## Funktionen

| | |
|---|---|
| **Nach Updates suchen** | Zeigt pro Programm „aktuell“ oder „Update: 3.0.6 → 3.0.8“ – und weist auf Homebrew-Apps hin, die noch nicht in deiner Liste stehen. Ein Klick nimmt sie auf. |
| **Ausgewählte / Alle aktualisieren** | Mit Live-Status pro Zeile und Protokoll. Braucht ein Update Administratorrechte, erscheint der normale macOS-Passwortdialog. |
| **Liste bearbeiten** | Einträge hinzufügen, deaktivieren, sortieren, löschen – oder einfach die Textdatei bearbeiten. Vorlagen für Homebrew-Apps, Kommandozeilen-Programme, „Alles auf einmal“ (`brew upgrade`) und den App Store (`mas`). |
| **Nichts geht verloren** | Ein Sammeleintrag (`brew upgrade --cask`) aktualisiert auch jede Homebrew-App, die keine eigene Zeile hat. |
| **Gesundheitscheck** | Ein Klick führt `brew doctor` aus und zeigt, ob Homebrew richtig eingerichtet ist. Nur eine Prüfung – es wird nichts verändert. |
| **Programme zu Homebrew überführen** | Durchsucht `/Applications` und gleicht mit dem Homebrew-Katalog ab. Markiert, was **empfohlen** ist, was sich **selbst aktualisiert**, was ein **Installationspaket** ist und was aus dem **App Store** kommt. Laufende Programme werden erkannt und nicht angefasst. |
| **Automatischer Lauf** | Wochentag und Uhrzeit im Fenster einstellen. Läuft über `launchd`, also auch ohne offenes Fenster. Bei Erfolg eine Mitteilung, bei Fehlern ein Dialog. |
| **Sprachen** | Deutsch, English, Français. Der Installer übernimmt die Sprache deines Macs; oben im Fenster lässt sie sich umschalten. |
| **Protokoll** | Alles landet in `~/Library/Logs/Updater.log` und ist in der Konsole-App lesbar. |

## Installation

**Voraussetzungen:** macOS 11 oder neuer, [Homebrew](https://brew.sh).

```bash
curl -fsSL https://raw.githubusercontent.com/paulmakesit/mac-brew-updater/main/install.sh -o install.sh
bash install.sh
```

> 💡 Du kannst `install.sh` vorher in Ruhe ansehen – es ist eine einzige, kommentierte Textdatei.

Danach liegt **„Updater“** auf dem Schreibtisch und in `~/Applications`. Doppelklick, fertig.

Der Installer legt nur Dateien in deinem Benutzerordner an und braucht kein `sudo`. Ein erneuter Aufruf aktualisiert das Programm; deine Liste und dein Zeitplan bleiben erhalten.

Sprache ausdrücklich wählen (`de`, `en` oder `fr`):

```bash
bash install.sh --lang de
```

### Deinstallation

```bash
bash install.sh --uninstall
```

Entfernt App, Hintergrunddienste und Skripte. Deine Liste (`~/Updater/updates.conf`) bleibt liegen, falls du sie später wieder brauchst.

## So funktioniert es

```
~/Updater/updates.conf       deine Update-Liste:  Produkt | Was es macht | Befehl
~/Updater/updater.sh         arbeitet die Liste ab (auch für den wöchentlichen Lauf)
~/Updater/adopt.sh           übergibt vorhandene Apps an Homebrew (brew install --cask --adopt)
~/Updater/askpass.sh         macOS-Passwortdialog, falls Homebrew sudo braucht
~/Updater/gui/               das Fenster: kleiner Python-Webserver + eine HTML-Datei
~/Applications/Updater.app   öffnet das Fenster
~/Library/LaunchAgents/      de.local.updater (wöchentlich) und de.local.updater.gui (Fenster)
```

Die Update-Liste ist eine einfache Textdatei:

```text
Homebrew            | Paketlisten von Homebrew aktualisieren    | brew update
Homebrew-Programme  | Alle Kommandozeilen-Programme             | brew upgrade --formula
iTerm2              | Terminal                                  | brew upgrade --cask iterm2
Homebrew-Apps       | Alle übrigen Homebrew-Apps                | brew upgrade --cask
# App Store         | App-Store-Apps (benötigt mas)             | mas upgrade
Homebrew            | Alte Versionen und Downloads aufräumen    | brew cleanup
```

Zeilen mit `#` sind deaktiviert. Jeder Befehl ist erlaubt – der Updater ist nicht auf Homebrew beschränkt.

## Datenschutz & Sicherheit

- **Keine Datensammlung.** Der Updater hat keine Telemetrie, keine Statistik, kein Konto und keinen eigenen Server. Die einzigen Netzwerkzugriffe sind die von Homebrew selbst.
- **Nur lokal.** Das Fenster ist ausschließlich auf deinem eigenen Mac erreichbar (`127.0.0.1`), nicht aus dem Netzwerk.
- **Geschützt.** Jede Anfrage braucht einen zufälligen Schlüssel, der nur in deinem Benutzerordner liegt (Dateirechte `600`). Fremde Webseiten können also keine Befehle auslösen.
- **Passwörter werden nie gespeichert.** Sie gehen direkt vom macOS-Dialog an `sudo`.
- **Deine Daten bleiben bei dir.** App-Liste, Einstellungen und Protokoll liegen in `~/Updater` und `~/Library/Logs` – nirgendwo sonst.

## Häufige Fragen

**Bleiben meine Einstellungen erhalten, wenn eine App an Homebrew übergeben wird?**
Ja. Programme speichern ihre Daten in `~/Library`, nicht in der App selbst. Homebrew übernimmt nur die App (`--adopt`) oder ersetzt sie durch die neueste Version (`--force`). Ausnahme: `brew uninstall --zap` löscht auch Daten – das verwendet der Updater nie.

**Warum werden manche Apps nicht empfohlen?**
Apps, die sich zuverlässig selbst aktualisieren (Browser, Chat-Apps), brauchen Homebrew nicht. Apps aus Installationspaketen (z. B. Office-Pakete, VPN-Clients) greifen tief ins System ein; eine Neuinstallation bringt dort mehr Risiko als Nutzen. Du kannst sie trotzdem auswählen.

**Und App-Store-Apps?**
Die aktualisiert der App Store (Einstellungen → Automatische Updates). Wer sie in die Liste aufnehmen möchte: `brew install mas` und den Eintrag `mas upgrade` aktivieren.

**Was passiert, wenn der Mac zur geplanten Zeit schläft?**
`launchd` holt den Lauf nach dem Aufwachen nach. War der Mac ausgeschaltet, fällt der Lauf in dieser Woche aus.

**Welcher Browser wird für das Fenster verwendet?**
Ist Chrome oder Brave installiert, öffnet sich das Fenster dort als eigenes App-Fenster ohne Adressleiste, sonst im Standardbrowser.

## Mitmachen

Ideen, Fehlerberichte, Übersetzungen und Pull Requests sind willkommen!

Die Quelltexte liegen in [`src/`](src/). `install.sh` wird daraus erzeugt:

```bash
bash build.sh
```

Bitte `install.sh` nicht direkt bearbeiten, sondern die Dateien in `src/` und danach neu bauen.

## Lizenz

[MIT](LICENSE) – frei verwendbar, auch kommerziell.

Dieses Projekt steht in keiner Verbindung zu Homebrew oder Apple.
