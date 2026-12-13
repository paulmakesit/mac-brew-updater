<p align="center">
  <img src="assets/icon.png" width="112" alt="Updater icon">
</p>

<h1 align="center">Updater for macOS</h1>

<p align="center">
  <b>Keep all your Mac apps up to date with one click – or automatically every week.</b><br>
  A lightweight window for Homebrew that also finds manually installed apps and takes them over.
</p>

<p align="center">
  <b>English</b> · <a href="README.de.md">Deutsch</a> · <a href="README.fr.md">Français</a>
</p>

<p align="center">
  <a href="#installation">Installation</a> ·
  <a href="#features">Features</a> ·
  <a href="#how-it-works">How it works</a> ·
  <a href="#privacy--security">Privacy</a> ·
  <a href="#faq">FAQ</a>
</p>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="assets/screenshot-en-dark.png">
    <img src="assets/screenshot-en-light.png" width="820" alt="Screenshot of the Updater window">
  </picture>
</p>

---

## Why?

Almost every Mac collects apps from all kinds of sources: downloaded DMGs, Homebrew, the App Store.
Some update themselves, others never do. Keeping everything current means clicking through a dozen update
dialogs – or typing Homebrew commands into Terminal.

**Updater** brings it together:

- 📋 **One list** of all updates – with product, description and the exact command that runs. No magic, everything is transparent.
- 🔍 **Finds manually installed apps** that are also available on Homebrew and takes them over with one click – settings and data are kept.
- ⏰ **Runs automatically** every week on the day and at the time you choose.
- 🌍 **Speaks your language**: English, German and French – switchable at any time in the window.
- 🍎 **Native Mac building blocks**: notifications, password dialog, desktop icon, light and dark mode.
- 🔒 **Private by design**: no account, no telemetry, no cloud. Nothing leaves your Mac except Homebrew’s own downloads.
- 🪶 **No dependencies**: only Bash and the Python that comes with the Command Line Tools. No Electron, no Node.

## Features

| | |
|---|---|
| **Check for updates** | Shows “up to date” or “Update: 3.0.6 → 3.0.8” for every app – and points out Homebrew apps that are not in your list yet, so you can add them with one click. |
| **Update selected / all** | Live status per line plus a log. If an update needs administrator rights, the normal macOS password dialog appears. |
| **Edit the list** | Add, disable, reorder and delete entries – or simply edit the text file. Templates for Homebrew apps, command-line tools, “everything at once” (`brew upgrade`) and the App Store (`mas`). |
| **Nothing slips through** | A catch-all entry (`brew upgrade --cask`) also updates every Homebrew app that has no line of its own. |
| **Health check** | One click runs `brew doctor` and tells you whether Homebrew is set up correctly. Read-only – it changes nothing. |
| **Move apps to Homebrew** | Scans `/Applications` and compares it with the Homebrew catalog. Marks what is **recommended**, what **updates itself**, what is an **installer package** and what comes from the **App Store**. Running apps are detected and left alone. |
| **Automatic run** | Choose weekday and time in the window. Runs via `launchd`, even when the window is closed. A notification on success, a dialog on errors. |
| **Languages** | English, Deutsch, Français. The installer picks your Mac’s language; you can switch at the top of the window. |
| **Log** | Everything is written to `~/Library/Logs/Updater.log` and readable in the Console app. |

## Installation

**Requirements:** macOS 11 or later, [Homebrew](https://brew.sh).

```bash
curl -fsSL https://raw.githubusercontent.com/paulmakesit/mac-brew-updater/main/install.sh -o install.sh
bash install.sh
```

> 💡 Feel free to read `install.sh` first – it is a single, commented text file.

Afterwards **“Updater”** is on your desktop and in `~/Applications`. Double-click it and you’re done.

The installer only writes to your home folder and does not need `sudo`. Running it again updates the app; your list and schedule are kept.

To choose a language explicitly (`en`, `de` or `fr`):

```bash
bash install.sh --lang en
```

### Uninstall

```bash
bash install.sh --uninstall
```

Removes the app, background services and scripts. Your list (`~/Updater/updates.conf`) stays in case you need it again.

## How it works

```
~/Updater/updates.conf       your update list:  Product | What it does | Command
~/Updater/updater.sh         works through the list (also for the weekly run)
~/Updater/adopt.sh           hands existing apps over to Homebrew (brew install --cask --adopt)
~/Updater/askpass.sh         macOS password dialog in case Homebrew needs sudo
~/Updater/gui/               the window: a small Python web server + one HTML file
~/Applications/Updater.app   opens the window
~/Library/LaunchAgents/      de.local.updater (weekly) and de.local.updater.gui (window)
```

The update list is a plain text file:

```text
Homebrew            | Update Homebrew package lists             | brew update
Homebrew tools      | All command-line tools                    | brew upgrade --formula
iTerm2              | Terminal                                  | brew upgrade --cask iterm2
Homebrew apps       | All other Homebrew apps                   | brew upgrade --cask
# App Store         | App Store apps (requires mas)             | mas upgrade
Homebrew            | Remove old versions and downloads         | brew cleanup
```

Lines starting with `#` are disabled. Any command is allowed – Updater is not limited to Homebrew.

## Privacy & security

- **No data collection.** Updater has no telemetry, no analytics, no account and no server of its own. The only network traffic is what Homebrew itself does.
- **Local only.** The window is served exclusively on your own Mac (`127.0.0.1`) and is not reachable from your network.
- **Protected.** Every request needs a random key stored only in your home folder (file permissions `600`), so other websites cannot trigger commands.
- **Passwords are never stored.** They go straight from the macOS dialog to `sudo`.
- **Your data stays yours.** Your app list, settings and log live in `~/Updater` and `~/Library/Logs` – nowhere else.

## FAQ

**Are my settings kept when an app is moved to Homebrew?**
Yes. Apps store their data in `~/Library`, not inside the app itself. Homebrew either just takes over the app (`--adopt`) or replaces it with the latest version (`--force`). Exception: `brew uninstall --zap` also deletes data – Updater never uses it.

**Why are some apps not recommended?**
Apps that reliably update themselves (browsers, chat apps) don’t need Homebrew. Apps from installer packages (e.g. office suites, VPN clients) change system components; reinstalling them carries more risk than benefit. You can still select them.

**What about App Store apps?**
The App Store updates them (Settings → Automatic Updates). To include them in the list: `brew install mas` and enable the `mas upgrade` entry.

**What happens if my Mac is asleep at the scheduled time?**
`launchd` runs the job after waking up. If the Mac was switched off, that week’s run is skipped.

**Which browser is used for the window?**
If Chrome or Brave is installed, the window opens there as a separate app window without an address bar; otherwise in your default browser.

## Contributing

Ideas, bug reports, translations and pull requests are welcome!

The sources live in [`src/`](src/). `install.sh` is generated from them:

```bash
bash build.sh
```

Please don’t edit `install.sh` directly – change the files in `src/` and rebuild.
Translations live in `src/index.html` (window), `src/gui.py`, `src/updater.sh`, `src/askpass.sh` and `src/install-head.sh`.

## License

[MIT](LICENSE) – free to use, including commercially.

This project is not affiliated with Homebrew or Apple.
