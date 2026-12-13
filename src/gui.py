#!/usr/bin/env python3
"""Updater – app window backend.

Small local web server, reachable only on 127.0.0.1 and protected by a
random token. Runs permanently as a LaunchAgent (de.local.updater.gui);
Updater.app only opens the window.
"""
import atexit
import datetime
import json
import os
import plistlib
import re
import secrets
import shutil
import subprocess
import sys
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qs, urlparse

HOME = os.path.expanduser("~")
UPD = os.path.join(HOME, "Updater")
CONF = os.path.join(UPD, "updates.conf")
RUNNER = os.path.join(UPD, "updater.sh")
ADOPTER = os.path.join(UPD, "adopt.sh")
IGNOREFILE = os.path.join(UPD, "ignore.json")
SETTINGS = os.path.join(UPD, "settings.json")
LASTRUN = os.path.join(UPD, "last-run.json")
HTML = os.path.join(UPD, "gui", "index.html")
STATEFILE = os.path.join(UPD, ".gui")
SCHED = os.path.join(UPD, "schedule.json")
LOG = os.path.join(HOME, "Library", "Logs", "Updater.log")
LAUNCHD_LOG = os.path.join(HOME, "Library", "Logs", "Updater-launchd.log")
LABEL = "de.local.updater"
PLIST = os.path.join(HOME, "Library", "LaunchAgents", LABEL + ".plist")
BASE_PORT = int(os.environ.get("UPDATER_PORT", "47811"))
TOKENFILE = os.path.join(UPD, ".gui-token")

os.environ["PATH"] = "/opt/homebrew/bin:/opt/homebrew/sbin:/usr/local/bin:" + os.environ.get("PATH", "/usr/bin:/bin:/usr/sbin:/sbin")
os.environ["HOMEBREW_NO_ENV_HINTS"] = "1"



def load_token():
    """The token survives restarts so that open windows keep working."""
    try:
        with open(TOKENFILE) as f:
            t = f.read().strip()
        if len(t) >= 20:
            return t
    except OSError:
        pass
    t = secrets.token_urlsafe(24)
    old = os.umask(0o077)
    with open(TOKENFILE, "w") as f:
        f.write(t + "\n")
    os.umask(old)
    return t


TOKEN = load_token()
PORT = BASE_PORT
LANGS = ("de", "en", "fr")
MSG = {
    "busy": {"de": "Es läuft bereits ein Vorgang.", "en": "Another task is already running.",
             "fr": "Une autre opération est déjà en cours."},
    "nosel": {"de": "Keine aktiven Einträge ausgewählt.", "en": "No active entries selected.",
              "fr": "Aucune entrée active sélectionnée."},
    "noapps": {"de": "Keine Programme ausgewählt.", "en": "No apps selected.", "fr": "Aucune application sélectionnée."},
    "locked": {"de": "Während eines Vorgangs kann die Liste nicht geändert werden.",
               "en": "The list can’t be changed while a task is running.",
               "fr": "La liste ne peut pas être modifiée pendant une opération."},
    "sched": {"de": "Zeitplan konnte nicht aktiviert werden: ", "en": "Could not activate the schedule: ",
              "fr": "Impossible d’activer la planification : "},
    "nobrew": {"de": "brew outdated lieferte keine Daten", "en": "brew outdated returned no data",
               "fr": "brew outdated n’a renvoyé aucune donnée"},
    "nocat": {"de": "Homebrew-Katalog nicht gefunden. Bitte im Terminal einmal „brew update“ ausführen.",
              "en": "Homebrew catalog not found. Please run “brew update” once in Terminal.",
              "fr": "Catalogue Homebrew introuvable. Veuillez exécuter « brew update » une fois dans le Terminal."},
    "baddata": {"de": "Ungültige Daten", "en": "Invalid data", "fr": "Données invalides"},
    "open": {"de": "Bitte den Updater über das Symbol auf dem Schreibtisch öffnen.",
             "en": "Please open Updater using the icon on your desktop.",
             "fr": "Veuillez ouvrir Updater avec l’icône sur votre bureau."},
    "header": {"de": ["Updater – deine Update-Liste (auch über die Oberfläche bearbeitbar)",
                      "Format pro Zeile:   Produkt | Was es macht | Befehl",
                      "Zeilen, die mit # beginnen, sind deaktiviert."],
               "en": ["Updater – your update list (can also be edited in the app)",
                      "Format per line:   Product | What it does | Command",
                      "Lines starting with # are disabled."],
               "fr": ["Updater – votre liste de mises à jour (modifiable aussi dans l’application)",
                      "Format par ligne :   Produit | Ce que ça fait | Commande",
                      "Les lignes commençant par # sont désactivées."]},
    "next": {"de": "Nächster automatischer Lauf: {}", "en": "Next automatic run: {}",
             "fr": "Prochaine exécution automatique : {}"},
    "catchName": {"de": "Homebrew-Apps", "en": "Homebrew apps", "fr": "Applications Homebrew"},
    "catchDesc": {"de": "Alle übrigen Homebrew-Apps", "en": "All other Homebrew apps",
                  "fr": "Toutes les autres applications Homebrew"},
    "catchAdded": {"de": "Neuer Eintrag in deiner Liste: „brew upgrade --cask“ (alle übrigen Homebrew-Apps).",
                   "en": "New entry in your list: “brew upgrade --cask” (all other Homebrew apps).",
                   "fr": "Nouvelle entrée dans votre liste : « brew upgrade --cask » (toutes les autres applications Homebrew)."},
    "off": {"de": "Automatischer Lauf ist ausgeschaltet.", "en": "Automatic run is turned off.",
            "fr": "L’exécution automatique est désactivée."},
}


def get_lang():
    try:
        with open(SETTINGS) as f:
            lang = json.load(f).get("lang")
        if lang in LANGS:
            return lang
    except Exception:
        pass
    return "en"


def load_settings():
    try:
        with open(SETTINGS) as f:
            data = json.load(f)
        return data if isinstance(data, dict) else {}
    except Exception:
        return {}


def save_settings(data):
    with open(SETTINGS, "w") as f:
        json.dump(data, f)


def set_lang(lang):
    if lang not in LANGS:
        raise ValueError(lang)
    data = load_settings()
    data["lang"] = lang
    save_settings(data)


def M(key):
    return MSG[key].get(get_lang(), MSG[key]["en"])


class UserError(RuntimeError):
    pass


# ---------------------------------------------------------------- update list
def load_entries():
    entries = []
    if not os.path.exists(CONF):
        return entries
    with open(CONF, encoding="utf-8") as f:
        for raw in f:
            line = raw.strip()
            if not line:
                continue
            disabled = line.startswith("#")
            body = line.lstrip("#").strip() if disabled else line
            parts = body.split("|", 2)
            if len(parts) < 3:
                continue
            p, d, c = (x.strip() for x in parts)
            if not p or not c:
                continue
            if disabled and (p.startswith("Format") or ":" in p or p.startswith("-")):
                continue
            entries.append({"product": p, "desc": d, "cmd": c, "enabled": not disabled})
    return entries


def _clean(s, allow_pipe=False):
    s = " ".join(str(s).split())
    return s if allow_pipe else s.replace("|", "/")


def save_entries(entries):
    lines = ["# " + "=" * 69] + ["#  " + h for h in M("header")] + ["# " + "=" * 69, ""]
    for e in entries:
        p, d, c = _clean(e.get("product", "")), _clean(e.get("desc", "")), _clean(e.get("cmd", ""), True)
        if not p or not c:
            continue
        prefix = "" if e.get("enabled", True) else "# "
        lines.append(f"{prefix}{p:<19} | {d:<41} | {c}")
    if os.path.exists(CONF):
        shutil.copy2(CONF, CONF + ".bak")
    tmp = CONF + ".tmp"
    with open(tmp, "w", encoding="utf-8") as f:
        f.write("\n".join(lines) + "\n")
    os.replace(tmp, CONF)


# ------------------------------------------------------------------- schedule
def load_schedule():
    if os.path.exists(SCHED):
        try:
            with open(SCHED) as f:
                s = json.load(f)
            return {k: s[k] for k in ("enabled", "weekday", "hour", "minute")}
        except Exception:
            pass
    s = {"enabled": os.path.exists(PLIST), "weekday": 1, "hour": 10, "minute": 0}
    if os.path.exists(PLIST):
        try:
            with open(PLIST, "rb") as f:
                ci = plistlib.load(f).get("StartCalendarInterval", {})
            s.update(weekday=int(ci.get("Weekday", 1)) % 7, hour=int(ci.get("Hour", 10)),
                     minute=int(ci.get("Minute", 0)))
        except Exception:
            pass
    return s


def next_run(s):
    """Next run as "YYYY-MM-DD HH:MM" (local time) or None."""
    if not s["enabled"]:
        return None
    now = datetime.datetime.now()
    py_wd = (s["weekday"] + 6) % 7  # launchd: 0 = So, 1 = Mo … / Python: 0 = Mo
    for d in range(0, 8):
        cand = (now + datetime.timedelta(days=d)).replace(hour=s["hour"], minute=s["minute"], second=0, microsecond=0)
        if cand.weekday() == py_wd and cand > now:
            return cand.strftime("%Y-%m-%d %H:%M")
    return None


def launchctl(*args):
    return subprocess.run(["launchctl", *args], capture_output=True, text=True)


def apply_schedule(s):
    s = {"enabled": bool(s.get("enabled")),
         "weekday": int(s.get("weekday", 1)) % 7,
         "hour": max(0, min(23, int(s.get("hour", 10)))),
         "minute": max(0, min(59, int(s.get("minute", 0))))}
    domain = f"gui/{os.getuid()}"
    launchctl("bootout", f"{domain}/{LABEL}")
    if s["enabled"]:
        os.makedirs(os.path.dirname(PLIST), exist_ok=True)
        with open(PLIST, "wb") as f:
            plistlib.dump({
                "Label": LABEL,
                "ProgramArguments": ["/bin/bash", RUNNER, "--all"],
                "StartCalendarInterval": {"Weekday": s["weekday"], "Hour": s["hour"], "Minute": s["minute"]},
                "StandardOutPath": LAUNCHD_LOG,
                "StandardErrorPath": LAUNCHD_LOG,
            }, f)
        err = ""
        for _ in range(8):  # bootout is asynchronous – retry briefly
            r = launchctl("bootstrap", domain, PLIST)
            if r.returncode == 0:
                err = ""
                break
            err = (r.stderr or r.stdout).strip()
            time.sleep(0.5)
        if err:
            raise UserError(M("sched") + err)
    elif os.path.exists(PLIST):
        os.remove(PLIST)
    with open(SCHED, "w") as f:
        json.dump(s, f)
    return s


# ----------------------------------------------------------------- update run
RUN = {"running": False, "ids": [], "status": {}, "lines": [], "rc": None,
       "started": None, "finished": None, "log_offset": 0, "message": ""}
RUN_LOCK = threading.Lock()


def start_run(ids):
    with RUN_LOCK:
        if RUN["running"] or ADOPT["running"] or DOCTOR["running"]:
            raise UserError(M("busy"))
        entries = load_entries()
        pos, mapping = 0, {}
        for i, e in enumerate(entries):
            if e["enabled"]:
                pos += 1
                mapping[i] = pos
        ids = [i for i in ids if i in mapping]
        if not ids:
            raise UserError(M("nosel"))
        try:
            offset = os.path.getsize(LOG)
        except OSError:
            offset = 0
        RUN.update(running=True, ids=ids, status={str(i): "waiting" for i in ids}, lines=[], rc=None,
                   started=time.time(), finished=None, log_offset=offset, message="")
        proc = subprocess.Popen(["/bin/bash", RUNNER, "--run", ",".join(str(mapping[i]) for i in ids)],
                                stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True,
                                env=dict(os.environ, UPDATER_FROM_GUI="1"))
    threading.Thread(target=_follow, args=(proc, ids), daemon=True).start()


def _follow(proc, ids):
    k = -1
    for line in proc.stdout:
        line = line.rstrip("\n")
        RUN["lines"].append(line)
        if line.startswith("▶"):
            k += 1
            if k < len(ids):
                RUN["status"][str(ids[k])] = "running"
        elif line.strip().startswith("✓") and 0 <= k < len(ids):
            RUN["status"][str(ids[k])] = "ok"
        elif line.strip().startswith("✗") and 0 <= k < len(ids):
            RUN["status"][str(ids[k])] = "error"
    rc = proc.wait()
    if k < 0 and rc != 0:
        RUN["message"] = "busy"
        for i in ids:
            RUN["status"][str(i)] = "skipped"
    RUN.update(running=False, rc=rc, finished=time.time())


def read_log(offset=None, tail=60000):
    try:
        size = os.path.getsize(LOG)
    except OSError:
        return ""
    start = offset if offset is not None else max(0, size - tail)
    start = max(start, size - 400000)
    with open(LOG, "rb") as f:
        f.seek(start)
        return f.read().decode("utf-8", "replace")


def last_run():
    """Result of the last run: {"time": "YYYY-MM-DD HH:MM:SS", "ok": n, "fail": n}."""
    try:
        with open(LASTRUN) as f:
            d = json.load(f)
        return {"time": d["time"], "ok": int(d["ok"]), "fail": int(d["fail"])}
    except Exception:
        pass
    # older versions: read the result from the log
    for line in reversed(read_log(tail=20000).splitlines()):
        m = re.match(r"^(\d{4}-\d\d-\d\d \d\d:\d\d:\d\d)\s+===== \w+: (\d+) \D+, (\d+) \D+=====", line)
        if m:
            return {"time": m.group(1), "ok": int(m.group(2)), "fail": int(m.group(3))}
    return None


# ----------------------------------------------------------- outdated packages
def outdated():
    r = subprocess.run(["brew", "outdated", "--json=v2"], capture_output=True, text=True, timeout=300)
    try:
        data = json.loads(r.stdout or "{}")
    except ValueError:
        raise UserError((r.stderr or M("nobrew")).strip())

    def ver(v):
        return ", ".join(v) if isinstance(v, list) else str(v or "")
    return {
        "formulae": {f["name"]: {"installed": ver(f.get("installed_versions")), "current": ver(f.get("current_version"))}
                     for f in data.get("formulae", [])},
        "casks": {c["name"]: {"installed": ver(c.get("installed_versions")), "current": ver(c.get("current_version"))}
                  for c in data.get("casks", [])},
        "checked": int(time.time()),
        "notListed": [x for x in not_listed() if x["token"] not in set(load_settings().get("nlDismissed", []))],
    }


# --------------------------------------------------- adoption into Homebrew
ADOPT = {"running": False, "keys": [], "status": {}, "msg": {}, "lines": [], "log_offset": 0,
         "started": None, "meta": {}, "added": []}


def load_ignore():
    try:
        with open(IGNOREFILE) as f:
            return set(json.load(f))
    except Exception:
        return set()


def save_ignore(tokens):
    with open(IGNOREFILE, "w") as f:
        json.dump(sorted(tokens), f, indent=1)


def _cask_db():
    """All casks from the local Homebrew API cache (kept current by "brew update")."""
    cache = subprocess.run(["brew", "--cache"], capture_output=True, text=True).stdout.strip()
    path = os.path.join(cache, "api", "cask.jws.json")
    if not os.path.exists(path):
        subprocess.run(["brew", "update"], capture_output=True, text=True, timeout=600)
    if not os.path.exists(path):
        raise UserError(M("nocat"))
    with open(path, encoding="utf-8") as f:
        data = json.load(f)
    payload = data.get("payload", data) if isinstance(data, dict) else data
    return json.loads(payload) if isinstance(payload, str) else payload


def _app_names(cask):
    """Names of the .app bundles a cask puts into /Applications."""
    names, pkg = [], False
    for art in cask.get("artifacts", []) or []:
        if not isinstance(art, dict):
            continue
        if "pkg" in art:
            pkg = True
        for a in art.get("app", []) or []:
            if isinstance(a, str):
                names.append(os.path.basename(a))
            elif isinstance(a, dict) and a.get("target"):
                names[-1:] = [os.path.basename(a["target"])]
    return names, pkg


def _installed_apps():
    apps = {}
    dirs = os.environ.get("UPDATER_APP_DIRS", "").split(":") if os.environ.get("UPDATER_APP_DIRS") else \
        ["/Applications", "/Applications/Utilities", os.path.join(HOME, "Applications")]
    for d in dirs:
        try:
            for n in os.listdir(d):
                if n.endswith(".app") and n != "Updater.app" and n not in apps:
                    apps[n] = os.path.join(d, n)
        except OSError:
            pass
    return apps


def scan():
    db = _cask_db()
    by_app, by_token = {}, {}
    for c in db:
        names, pkg = _app_names(c)
        info = {"token": c.get("token"), "name": (c.get("name") or [c.get("token")])[0],
                "desc": c.get("desc") or "", "auto_updates": bool(c.get("auto_updates")), "pkg": pkg,
                "apps": names}
        by_token[info["token"]] = info
        for n in names:
            by_app.setdefault(n.lower(), []).append(info)

    installed_tokens = [t for t in subprocess.run(["brew", "list", "--cask", "-1"], capture_output=True,
                                                  text=True).stdout.split() if t]
    managed = set()
    for t in installed_tokens:
        for n in by_token.get(t, {}).get("apps", []):
            managed.add(n.lower())

    procs = subprocess.run(["ps", "-axo", "command="], capture_output=True, text=True).stdout
    ignore = load_ignore()
    candidates = []
    for app, path in sorted(_installed_apps().items(), key=lambda x: x[0].lower()):
        if app.lower() in managed:
            continue
        if app.lower() in by_app:
            # Bei mehreren Treffern (z. B. firefox, firefox@beta) den normalen Cask bevorzugen
            info = sorted(by_app[app.lower()], key=lambda i: ("@" in i["token"], len(i["token"])))[0]
        else:
            # installer packages name no app – guess from the app name
            guess = app[:-4].lower().replace(" ", "-")
            info = by_token.get(guess)
            if not info or info["token"] in installed_tokens:
                continue
        appstore = os.path.isdir(os.path.join(path, "Contents", "_MASReceipt"))
        kind = "appstore" if appstore else "pkg" if info["pkg"] else "auto" if info["auto_updates"] else "ok"
        candidates.append(dict(info, app=app, kind=kind, ignored=info["token"] in ignore,
                               running=f"/{app}/Contents/MacOS/" in procs))

    formula_listed = any(e["cmd"].startswith("brew upgrade") and "--cask" not in e["cmd"] for e in load_entries())
    return {"candidates": candidates, "notListed": not_listed(installed_tokens, by_token),
            "formulaListed": formula_listed}


def add_entries(items):
    """Add list entries for casks (before a final "brew cleanup")."""
    entries = load_entries()
    have = {e["cmd"] for e in entries}
    new = []
    for it in items:
        cmd = it["cmd"] if it.get("cmd") else f"brew upgrade --cask {it['token']}"
        if cmd not in have:
            new.append({"product": it.get("name") or it.get("token"), "desc": it.get("desc", ""), "cmd": cmd,
                        "enabled": True})
            have.add(cmd)
    if not new:
        return 0
    pos = len(entries)
    if entries and entries[-1]["cmd"].strip() == "brew cleanup":
        pos -= 1
    entries[pos:pos] = new
    save_entries(entries)
    return len(new)


CATCH_ALL = ("brew upgrade --cask", "brew upgrade")


def migrate():
    """One-time additions to an existing list. Each step runs only once, so an
    entry the user deleted on purpose does not come back."""
    data = load_settings()
    done = set(data.get("migrations", []))
    msgs = []
    if "catchall" not in done and os.path.exists(CONF):
        entries = load_entries()
        if not any(e["cmd"].strip() in CATCH_ALL for e in entries):
            add_entries([{"name": M("catchName"), "desc": M("catchDesc"), "cmd": "brew upgrade --cask"}])
            msgs.append(M("catchAdded"))
        done.add("catchall")
    data["migrations"] = sorted(done)
    save_settings(data)
    return msgs


# --------------------------------------------- casks missing from the list
def not_listed(installed_tokens=None, by_token=None):
    """Installed casks that have no entry of their own in the list."""
    if installed_tokens is None:
        installed_tokens = [t for t in subprocess.run(["brew", "list", "--cask", "-1"], capture_output=True,
                                                      text=True).stdout.split() if t]
    listed = {e["cmd"].split()[-1] for e in load_entries() if e["cmd"].startswith("brew upgrade --cask ")}
    if by_token is None:
        by_token = {}
        try:
            cache = subprocess.run(["brew", "--cache"], capture_output=True, text=True).stdout.strip()
            path = os.path.join(cache, "api", "cask.jws.json")
            if os.path.exists(path):
                wanted = set(installed_tokens) - listed
                with open(path, encoding="utf-8") as f:
                    data = json.load(f)
                payload = data.get("payload", data) if isinstance(data, dict) else data
                for c in (json.loads(payload) if isinstance(payload, str) else payload):
                    if c.get("token") in wanted:
                        by_token[c["token"]] = {"token": c["token"], "name": (c.get("name") or [c["token"]])[0],
                                                "desc": c.get("desc") or ""}
        except Exception:
            pass
    return [dict(by_token.get(t, {"token": t, "name": t, "desc": ""}), token=t)
            for t in installed_tokens if t not in listed]


# ----------------------------------------------------- health check (doctor)
DOCTOR = {"running": False, "rc": None, "warnings": 0, "output": "", "finished": None}


def _log(text):
    stamp = datetime.datetime.now().strftime("%Y-%m-%d %H:%M:%S")
    os.makedirs(os.path.dirname(LOG), exist_ok=True)
    with open(LOG, "a", encoding="utf-8") as f:
        for line in text.splitlines() or [""]:
            f.write(f"{stamp}  {line}\n")


def start_doctor():
    with RUN_LOCK:
        if RUN["running"] or ADOPT["running"] or DOCTOR["running"]:
            raise UserError(M("busy"))
        DOCTOR.update(running=True, rc=None, warnings=0, output="", finished=None)
    threading.Thread(target=_doctor, daemon=True).start()


def _doctor():
    try:
        r = subprocess.run(["brew", "doctor"], capture_output=True, text=True, timeout=600)
        out = ((r.stdout or "") + (r.stderr or "")).strip()
        rc = r.returncode
    except Exception as e:  # brew missing, timeout …
        out, rc = str(e), 1
    warnings = len(re.findall(r"^Warning:", out, re.M))
    if rc and not warnings:
        warnings = 1
    _log("===== brew doctor =====\n" + out + f"\n===== brew doctor: {warnings} =====")
    DOCTOR.update(running=False, rc=rc, warnings=warnings, output=out, finished=time.time())


def start_adopt(items, force):
    with RUN_LOCK:
        if RUN["running"] or ADOPT["running"]:
            raise UserError(M("busy"))
        items = [i for i in items if i.get("token") and i.get("app")]
        if not items:
            raise UserError(M("noapps"))
        try:
            offset = os.path.getsize(LOG)
        except OSError:
            offset = 0
        keys = [i["token"] for i in items]
        ADOPT.update(running=True, keys=keys, status={k: "waiting" for k in keys}, msg={}, lines=[],
                     log_offset=offset, started=time.time(), meta={i["token"]: i for i in items}, added=[])
        args = [f"{i['token']}:{1 if force else 0}:{i['app']}" for i in items]
        proc = subprocess.Popen(["/bin/bash", ADOPTER, *args], stdout=subprocess.PIPE,
                                stderr=subprocess.STDOUT, text=True)
    threading.Thread(target=_follow_adopt, args=(proc,), daemon=True).start()


def _follow_adopt(proc):
    for line in proc.stdout:
        line = line.rstrip("\n")
        ADOPT["lines"].append(line)
        sym, _, rest = line.partition(" ")
        token, _, text = rest.partition(" ")
        if token in ADOPT["status"]:
            ADOPT["status"][token] = {"▶": "running", "✓": "ok", "✗": "error"}.get(sym, ADOPT["status"][token])
            if text:
                ADOPT["msg"][token] = text
    proc.wait()
    ok = [ADOPT["meta"][k] for k, v in ADOPT["status"].items() if v == "ok"]
    try:
        add_entries(ok)
        ADOPT["added"] = [i["token"] for i in ok]
    finally:
        ADOPT["running"] = False


# --------------------------------------------------------------------- server
class Handler(BaseHTTPRequestHandler):
    server_version = "Updater"

    def log_message(self, *args):
        pass

    def _host_ok(self):
        return self.headers.get("Host", "") in (f"127.0.0.1:{PORT}", f"localhost:{PORT}")

    def _token_ok(self):
        return secrets.compare_digest(self.headers.get("X-Token", ""), TOKEN)

    def _send(self, code, body, ctype="application/json; charset=utf-8"):
        if isinstance(body, (dict, list)):
            body = json.dumps(body, ensure_ascii=False)
        data = body.encode("utf-8") if isinstance(body, str) else body
        self.send_response(code)
        self.send_header("Content-Type", ctype)
        self.send_header("Content-Length", str(len(data)))
        self.send_header("Cache-Control", "no-store")
        self.send_header("X-Frame-Options", "DENY")
        self.end_headers()
        self.wfile.write(data)

    def _state(self):
        s = load_schedule()
        return {"entries": load_entries(), "schedule": s, "nextRun": next_run(s), "lastRun": last_run(), "lang": get_lang(),
                "run": {k: RUN[k] for k in ("running", "ids", "status", "rc", "message")}}

    def do_GET(self):
        if not self._host_ok():
            return self._send(403, {"error": "forbidden"})
        u = urlparse(self.path)
        if u.path == "/":
            if not secrets.compare_digest(parse_qs(u.query).get("t", [""])[0], TOKEN):
                return self._send(403, "<h3>" + M("open") + "</h3>",
                                  "text/html; charset=utf-8")
            with open(HTML, encoding="utf-8") as f:
                return self._send(200, f.read(), "text/html; charset=utf-8")
        if not self._token_ok():
            return self._send(403, {"error": "forbidden"})
        if u.path == "/api/ping":
            return self._send(200, {"ok": True})
        if u.path == "/api/state":
            return self._send(200, self._state())
        if u.path == "/api/run":
            out = {k: RUN[k] for k in ("running", "ids", "status", "rc", "message", "lines")}
            out["log"] = read_log(RUN["log_offset"]) if RUN["started"] else ""
            return self._send(200, out)
        if u.path == "/api/scan":
            try:
                return self._send(200, scan())
            except Exception as e:
                return self._send(500, {"error": str(e)})
        if u.path == "/api/adopt":
            out = {k: ADOPT[k] for k in ("running", "keys", "status", "msg", "added")}
            out["log"] = read_log(ADOPT["log_offset"]) if ADOPT["started"] else ""
            return self._send(200, out)
        if u.path == "/api/doctor":
            return self._send(200, DOCTOR)
        if u.path == "/api/log":
            return self._send(200, {"log": read_log()})
        if u.path == "/api/outdated":
            try:
                return self._send(200, outdated())
            except Exception as e:
                return self._send(500, {"error": str(e)})
        return self._send(404, {"error": "not found"})

    def do_POST(self):
        if not (self._host_ok() and self._token_ok()
                and self.headers.get("Content-Type", "").startswith("application/json")):
            return self._send(403, {"error": "forbidden"})
        length = int(self.headers.get("Content-Length", "0") or 0)
        if length > 1_000_000:
            return self._send(413, {"error": "too large"})
        try:
            body = json.loads(self.rfile.read(length) or b"{}")
        except ValueError:
            return self._send(400, {"error": M("baddata")})
        path = urlparse(self.path).path
        try:
            if path == "/api/entries":
                if RUN["running"] or ADOPT["running"]:
                    raise UserError(M("locked"))
                save_entries(body.get("entries", []))
                RUN.update(ids=[], status={})  # Positionen haben sich evtl. verschoben
                return self._send(200, self._state())
            if path == "/api/run":
                start_run([int(i) for i in body.get("ids", [])])
                return self._send(200, {"ok": True})
            if path == "/api/settings":
                set_lang(str(body.get("lang", "")))
                return self._send(200, {"ok": True})
            if path == "/api/adopt":
                start_adopt(body.get("items", []), bool(body.get("force")))
                return self._send(200, {"ok": True})
            if path == "/api/addentries":
                if RUN["running"] or ADOPT["running"]:
                    raise UserError(M("locked"))
                add_entries(body.get("items", []))
                return self._send(200, self._state())
            if path == "/api/doctor":
                start_doctor()
                return self._send(200, {"ok": True})
            if path == "/api/nldismiss":
                data = load_settings()
                data["nlDismissed"] = sorted(set(data.get("nlDismissed", [])) | {str(t) for t in body.get("tokens", [])})
                save_settings(data)
                return self._send(200, {"ok": True})
            if path == "/api/ignore":
                ig = load_ignore()
                (ig.add if body.get("ignore", True) else ig.discard)(str(body.get("token", "")))
                save_ignore(ig)
                return self._send(200, {"ok": True})
            if path == "/api/schedule":
                apply_schedule(body)
                return self._send(200, self._state())
            if path == "/api/openlog":
                subprocess.Popen(["open", "-a", "Console", LOG])
                return self._send(200, {"ok": True})
            if path == "/api/editconf":
                subprocess.Popen(["open", "-e", CONF])
                return self._send(200, {"ok": True})
            if path == "/api/quit":
                self._send(200, {"ok": True})
                threading.Thread(target=self.server.shutdown, daemon=True).start()
                return None
        except Exception as e:
            return self._send(400, {"error": str(e)})
        return self._send(404, {"error": "not found"})


def main():
    global PORT
    server = None
    for p in range(BASE_PORT, BASE_PORT + 20):
        try:
            server = ThreadingHTTPServer(("127.0.0.1", p), Handler)
            PORT = p
            break
        except OSError:
            continue
    if server is None:
        sys.exit("Kein freier Port gefunden.")
    server.daemon_threads = True
    old = os.umask(0o077)
    with open(STATEFILE, "w") as f:
        f.write(f"{PORT} {TOKEN}\n")
    os.umask(old)
    atexit.register(lambda: os.path.exists(STATEFILE) and os.remove(STATEFILE))
    print(f"Updater-Oberfläche: http://127.0.0.1:{PORT}/?t={TOKEN}", flush=True)
    server.serve_forever()


if __name__ == "__main__":
    if sys.argv[1:2] == ["--set-lang"]:          # from the installer: set language
        set_lang(sys.argv[2])
    elif sys.argv[1:] == ["--migrate"]:             # from the installer: one-time list additions
        for msg in migrate():
            print(msg)
    elif sys.argv[1:] == ["--install-schedule"]:   # from the installer: (re)create schedule
        nxt = next_run(apply_schedule(load_schedule()))
        if nxt:
            fmt = {"de": "%d.%m.%Y, %H:%M", "fr": "%d/%m/%Y %H:%M"}.get(get_lang(), "%Y-%m-%d %H:%M")
            nxt = datetime.datetime.strptime(nxt, "%Y-%m-%d %H:%M").strftime(fmt)
        print(M("next").format(nxt) if nxt else M("off"))
    else:
        main()
