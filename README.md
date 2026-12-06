<p align="center">
  <img src="assets/icon.png" width="112" alt="Updater-Symbol">
</p>

<h1 align="center">Updater für macOS</h1>

<p align="center">
  <b>Alle deine Mac-Programme mit einem Klick aktuell halten – oder ganz automatisch jede Woche.</b><br>
  Eine schlanke Oberfläche für Homebrew, die auch von Hand installierte Apps findet und übernimmt.
</p>

<p align="center">
  <a href="#installation">Installation</a> ·
  <a href="#funktionen">Funktionen</a> ·
  <a href="#so-funktioniert-es">So funktioniert es</a> ·
  <a href="#häufige-fragen">FAQ</a> ·
  <a href="#english">English</a>
</p>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="assets/screenshot-dark.png">
    <img src="assets/screenshot-light.png" width="820" alt="Bildschirmfoto der Updater-Oberfläche">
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
- 🍎 **Native Mac-Bausteine**: Mitteilungen, Passwortdialog, Symbol auf dem Schreibtisch, Hell- und Dunkelmodus.
- 🪶 **Keine Abhängigkeiten**: nur Bash und das Python, das mit den Command Line Tools ohnehin auf dem Mac ist. Kein Electron, kein Node, keine Cloud.

## Funktionen

| | |
|---|---|
| **Nach Updates suchen** | Zeigt pro Programm „aktuell“ oder „Update: 3.7.5 → 3.7.6“. |
| **Ausgewählte / Alle aktualisieren** | Mit Live-Status pro Zeile und Protokoll. Braucht ein Update Administratorrechte, erscheint ein normaler macOS-Passwortdialog. |
| **Liste bearbeiten** | Einträge hinzufügen, deaktivieren, sortieren, löschen – oder einfach die Textdatei bearbeiten. Vorlagen für Homebrew-Apps, Kommandozeilen-Programme und den App Store (`mas`). |
| **Programme zu Homebrew überführen** | Durchsucht `/Applications` und gleicht mit dem Homebrew-Katalog ab. Markiert, was **empfohlen** ist, was sich **selbst aktualisiert**, was ein **Installationspaket** ist und was aus dem **App Store** kommt. Laufende Programme werden erkannt und nicht angefasst. |
| **Automatischer Lauf** | Wochentag und Uhrzeit in der Oberfläche einstellen. Läuft über `launchd`, also auch ohne offenes Fenster. Bei Erfolg eine Mitteilung, bei Fehlern ein Dialog. |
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

### Deinstallation

```bash
bash install.sh --uninstall
```

Entfernt App, Hintergrunddienste und Skripte. Deine Liste (`~/Updater/updates.conf`) bleibt liegen, falls du sie später wieder brauchst.

## So funktioniert es

```
~/Updater/updates.conf       Deine Update-Liste:  Produkt | Was es macht | Befehl
~/Updater/updater.sh         Arbeitet die Liste ab (auch für den wöchentlichen Lauf)
~/Updater/adopt.sh           Übergibt vorhandene Apps an Homebrew (brew install --cask --adopt)
~/Updater/askpass.sh         macOS-Passwortdialog, falls Homebrew sudo braucht
~/Updater/gui/               Oberfläche: kleiner Python-Webserver + eine HTML-Datei
~/Applications/Updater.app   Öffnet das Fenster
~/Library/LaunchAgents/      de.local.updater (wöchentlich) und de.local.updater.gui (Oberfläche)
```

Die Update-Liste ist eine einfache Textdatei:

```text
Homebrew            | Paketlisten von Homebrew aktualisieren    | brew update
Homebrew-Programme  | Alle Kommandozeilen-Programme             | brew upgrade --formula
iTerm2              | Terminal                                  | brew upgrade --cask iterm2
# App Store         | App-Store-Apps (benötigt mas)             | mas upgrade
Homebrew            | Alte Versionen und Downloads aufräumen    | brew cleanup
```

Zeilen mit `#` sind deaktiviert. Jeder Befehl ist erlaubt – der Updater ist nicht auf Homebrew beschränkt.

### Sicherheit

- Die Oberfläche ist **nur von deinem eigenen Mac** erreichbar (`127.0.0.1`), nicht aus dem Netzwerk.
- Jede Anfrage braucht einen zufälligen Schlüssel, der nur in deinem Benutzerordner liegt (Dateirechte `600`). Fremde Webseiten können also keine Befehle auslösen.
- Es werden keine Daten irgendwohin gesendet. Die einzigen Netzwerkzugriffe sind die von Homebrew selbst.
- Passwörter gehen direkt vom macOS-Dialog an `sudo` und werden nirgends gespeichert.

## Häufige Fragen

**Bleiben meine Einstellungen erhalten, wenn eine App an Homebrew übergeben wird?**
Ja. Programme speichern ihre Daten in `~/Library`, nicht in der App selbst. Homebrew übernimmt nur die App (`--adopt`) oder ersetzt sie durch die neueste Version (`--force`). Ausnahme: `brew uninstall --zap` löscht auch Daten – das verwendet der Updater nie.

**Warum werden manche Apps nicht empfohlen?**
Apps, die sich zuverlässig selbst aktualisieren (Browser, Chat-Apps), brauchen Homebrew nicht. Apps aus Installationspaketen (z. B. Office, VPN-Clients) greifen tief ins System ein; eine Neuinstallation bringt dort mehr Risiko als Nutzen. Du kannst sie trotzdem auswählen.

**Und App-Store-Apps?**
Die aktualisiert der App Store (Einstellungen → Automatische Updates). Wer sie in die Liste aufnehmen möchte: `brew install mas` und den Eintrag `mas upgrade` aktivieren.

**Was passiert, wenn der Mac zur geplanten Zeit schläft?**
`launchd` holt den Lauf nach dem Aufwachen nach. War der Mac ausgeschaltet, fällt der Lauf in dieser Woche aus.

**Welcher Browser wird für das Fenster verwendet?**
Ist Chrome oder Brave installiert, öffnet sich die Oberfläche dort als eigenes Fenster ohne Adressleiste, sonst im Standardbrowser.

## Mitmachen

Ideen, Fehlerberichte und Pull Requests sind willkommen!

Die Quelltexte liegen in [`src/`](src/). `install.sh` wird daraus erzeugt:

```bash
bash build.sh
```

Bitte `install.sh` nicht direkt bearbeiten, sondern die Dateien in `src/` und danach neu bauen.

## Lizenz

[MIT](LICENSE) – frei verwendbar, auch kommerziell.

Dieses Projekt steht in keiner Verbindung zu Homebrew oder Apple.

---

## English

**Updater** is a lightweight macOS GUI for keeping all your apps up to date with [Homebrew](https://brew.sh) – manually with one click, or automatically every week.

- A transparent list of update commands (product, description, command) stored in a plain text file
- Detects manually installed apps that are available as Homebrew casks and adopts them in one click (settings are kept)
- Weekly schedule via `launchd`, configurable in the UI
- Native macOS password dialog, notifications, light and dark mode
- No dependencies beyond Bash and the system Python; the UI only listens on `127.0.0.1` and is protected by a random token

```bash
curl -fsSL https://raw.githubusercontent.com/paulmakesit/mac-brew-updater/main/install.sh -o install.sh
bash install.sh
```

The UI is currently in German. Translations are welcome!
