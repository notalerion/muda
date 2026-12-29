#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""What the settings pages about apps need beyond the .desktop entries, as JSON.

  apps.py info                 packages of the apps, and which app opens what
  apps.py default APP TYPE...  APP opens these types from now on (through `gio mime`)
  apps.py roles                only the jobs and who does them: quick
  apps.py role ROLE APP [CMD]  APP does this job (assets/programs.json): its types, name and icon.
                               CMD is what the shell started until now, kept for the way back
  apps.py role ROLE            back to what was before the first choice
  apps.py startup              programs that start with the session
  apps.py startup FILE on|off  only the user's own folder is written

Nothing is installed or removed here. A choice is kept in USER/modules/apps/choice.json. Startup is the engine of modules/task-manager;
without that module `startup` answers null.
"""
import importlib.util
import json
import os
import re
import subprocess
import sys
import tempfile
from pathlib import Path

HOME = Path.home()
DATA = [Path(os.environ.get("XDG_DATA_HOME") or HOME / ".local/share"),
        *(Path(p) for p in (os.environ.get("XDG_DATA_DIRS") or "/usr/local/share:/usr/share").split(":") if p)]
CONFIG = [Path(os.environ.get("XDG_CONFIG_HOME") or HOME / ".config"),
          *(Path(p) for p in (os.environ.get("XDG_CONFIG_DIRS") or "/etc/xdg").split(":") if p)]
USER = Path(os.environ.get("MUDA_USER_DIR") or CONFIG[0] / "muda")
CHOICE = USER / "modules/apps/choice.json"
MIMEAPPS = CONFIG[0] / "mimeapps.list"
PARTS = ("Default Applications", "Added Associations")
PACMAN = Path("/var/lib/pacman/local")
APP = re.compile(r"[A-Za-z0-9_][A-Za-z0-9 _.+@-]*\Z")
TYPE = re.compile(r"[a-z0-9][a-z0-9.+_-]*/[A-Za-z0-9][A-Za-z0-9.+_-]*\Z")


def read(path):
    try:
        return Path(path).read_text(encoding="utf-8", errors="replace")
    except OSError:
        return ""


def sections(text):
    out, now = {}, None
    for line in text.splitlines():
        if line.startswith("["):
            now = out.setdefault(line.strip()[1:-1], {})
        elif now is not None and "=" in line and not line.startswith("#"):
            key, value = line.split("=", 1)
            now.setdefault(key.strip(), value.strip())
    return out


def entries():
    """id -> its files; the first folder wins, as for every program"""
    found = {}
    for folder in DATA:
        base = folder / "applications"
        for path in sorted(base.rglob("*.desktop")) if base.is_dir() else []:
            found.setdefault(str(path.relative_to(base)).replace("/", "-")[:-8], []).append(path)
    return found


def packages(files):
    """file -> facts of the pacman package that brought it"""
    if not files or not PACMAN.is_dir():
        return {}
    try:
        text = subprocess.run(["pacman", "--config", "/dev/null", "-Qo", "--", *files], capture_output=True, text=True, timeout=30,
                              env={**os.environ, "LC_ALL": "C"}).stdout
    except (OSError, subprocess.SubprocessError):
        return {}
    out, known = {}, {}
    for path, name, version in re.findall(r"^(.+) is owned by (\S+) (\S+)$", text, re.M):
        if name not in known:
            blocks = dict(re.findall(r"^%(\w+)%\n(.*)$", read(PACMAN / f"{name}-{version}" / "desc"), re.M))
            known[name] = {"kind": "package", "package": name, "version": version, "size": int(blocks.get("SIZE") or 0),
                           "date": int(blocks.get("INSTALLDATE") or 0), "url": blocks.get("URL", "")}
        out[path] = known[name]
    return out


def handlers(files):
    """type -> the app that opens it, by the order of the freedesktop MIME apps specification"""
    desktops = [d.lower() for d in (os.environ.get("XDG_CURRENT_DESKTOP") or "").split(":") if d]
    chosen, removed, added = {}, {}, {}
    for folder in [*CONFIG, *(d / "applications" for d in DATA)]:
        for name in [*(f"{d}-mimeapps.list" for d in desktops), "mimeapps.list"]:
            parts = sections(read(folder / name))
            for kind, value in parts.get("Default Applications", {}).items():
                for app in value.split(";"):
                    if app[:-8] in files:
                        chosen.setdefault(kind, app[:-8])
                        break
            for part, store in (("Removed Associations", removed), ("Added Associations", added)):
                for kind, value in parts.get(part, {}).items():
                    store.setdefault(kind, []).extend(a[:-8] for a in value.split(";") if a[:-8] in files)
    return chosen, removed, added


def info(quick=False):
    files = entries()
    owned = {} if quick else packages([str(p) for paths in files.values() for p in paths])
    chosen, removed, added = handlers(files)
    can, apps = {}, {}
    for name, paths in files.items():
        path = paths[0]
        entry = sections(read(path)).get("Desktop Entry", {})
        # The user's own copy of an entry still belongs to the package of the original
        fact = next((owned[str(p)] for p in paths if str(p) in owned), None)
        if not fact:
            try:
                date = int(path.stat().st_mtime)
            except OSError:
                date = 0
            flatpak = entry.get("X-Flatpak", "")
            fact = {"kind": "flatpak" if flatpak else "own", "package": flatpak, "version": "", "size": 0, "date": date, "url": ""}
        apps[name] = {**fact, "file": str(path)}
        for kind in entry.get("MimeType", "").split(";"):
            if kind and name not in removed.get(kind, []):
                can.setdefault(kind, []).append(name)
    for kind, names in added.items():
        can.setdefault(kind, []).extend(n for n in names if n not in can.get(kind, []))
    if quick:
        return {"roles": roles(files, can, chosen)}
    ends = {}
    for folder in reversed(DATA):
        for line in read(folder / "mime/globs2").splitlines():
            part = line.split(":")
            if len(part) >= 3 and re.match(r"\*\.[\w+-]+\Z", part[2]) and part[2][1:] not in ends.setdefault(part[1], []):
                ends[part[1]].append(part[2][1:])
    types = []
    for kind in sorted(set(can) | set(chosen)):
        link = kind.startswith("x-scheme-handler/")
        names = [kind.split("/", 1)[1].upper()] if link else ends.get(kind, [])
        if names and TYPE.match(kind):
            able = can.get(kind, [])
            now = chosen.get(kind) or (able[0] if able else "")
            types.append({"type": kind, "link": link, "ends": names, "app": now,
                          "apps": able if now in able or not now else [now, *able]})
    return {"apps": apps, "types": types, "roles": roles(files, can, chosen)}


def write(path, text):
    """Whole or not at all; a link stays a link"""
    path = path.resolve()
    path.parent.mkdir(parents=True, exist_ok=True)
    handle, name = tempfile.mkstemp(dir=path.parent, prefix=".muda-")
    try:
        with os.fdopen(handle, "w", encoding="utf-8") as out:
            out.write(text)
        os.chmod(name, path.stat().st_mode & 0o777 if path.exists() else 0o644)
        os.replace(name, path)
    except BaseException:
        os.unlink(name)
        raise


def jobs():
    return json.loads(read(Path(__file__).resolve().parents[2] / "assets/programs.json") or '{"roles":{}}')["roles"]


def choices():
    try:
        data = json.loads(read(CHOICE))
        return data["roles"] if data.get("format") == 1 and isinstance(data["roles"], dict) else {}
    except (ValueError, KeyError, AttributeError):
        return {}


def roles(files, can, chosen):
    """job -> the programs that can do it, the one that does it, and those to get"""
    picked, out = choices(), {}
    facts = {app: sections(read(paths[0])).get("Desktop Entry", {}) for app, paths in files.items()}
    for role, job in jobs().items():
        known = [p for p in job["programs"] if p["id"] in files]
        able = [p["id"] for p in known]
        for app, entry in facts.items():
            fits = (job["category"] in entry.get("Categories", "").split(";") if "category" in job
                    else bool(job["types"]) and app in can.get(job["types"][0], []))
            if app not in able and fits and "true" not in (entry.get("NoDisplay", "").lower(), entry.get("Hidden", "").lower()):
                able.append(app)
        mine = picked.get(role, {}).get("app", "")
        now = next((chosen[k] for k in job["types"][:1] if k in chosen), "") or (mine if mine in files else "") or (able[0] if able else "")
        out[role] = {"app": now, "apps": able, "kind": job.get("kind", ""), "chosen": role in picked,
                     "before": picked.get(role, {}).get("command", []),
                     "get": [{"name": p["name"], "package": p["package"]} for p in job["programs"] if p["package"] and p["id"] not in files]}
    return out


def mime_lines(kinds, new=None):
    """The user's own lines for these types as {part: {type: value}}; with `new` they are put in place, None takes one away"""
    lines = read(MIMEAPPS).splitlines()
    now, part = {p: {} for p in PARTS}, None
    out = []
    left = {p: dict((new or {}).get(p, {})) for p in PARTS}

    def finish():
        # What the part did not have yet goes to its end, before the empty lines
        at = len(out)
        while at and not out[at - 1].strip():
            at -= 1
        out[at:at] = [f"{k}={v}" for k, v in left.get(part, {}).items() if v is not None]
        left.pop(part, None)

    for line in lines:
        if line.startswith("["):
            finish()
            part = line.strip()[1:-1]
        elif part in now and "=" in line and not line.startswith("#"):
            kind = line.split("=", 1)[0].strip()
            if kind in kinds:
                now[part].setdefault(kind, line.split("=", 1)[1].strip())
                if part in left and kind in left[part]:
                    value = left[part].pop(kind)
                    if value is not None:
                        out.append(f"{kind}={value}")
                    continue
        out.append(line)
    finish()
    for name in PARTS:
        rest = {k: v for k, v in left.get(name, {}).items() if v is not None}
        if rest:
            out += [*([""] if out else []), f"[{name}]", *(f"{k}={v}" for k, v in rest.items())]
    if new is not None and out != lines:
        write(MIMEAPPS, "\n".join(out) + "\n")
    return now


def refresh_names():
    """The .desktop entries of the style follow the choice, if its module is there"""
    for root in modules_roots():
        script = Path(root) / "apps/apply.py"
        if script.is_file():
            subprocess.run([sys.executable, "-I", str(script), "refresh"], check=False, stdout=subprocess.DEVNULL, timeout=30)
            return


def set_role(role, app="", command="[]"):
    job, picked, files = jobs().get(role), choices(), entries()
    command = json.loads(command)
    if not job or app and (not APP.match(app) or app not in files):
        raise ValueError("not a job or an app")
    if not isinstance(command, list) or not all(isinstance(c, str) for c in command):
        raise ValueError("not a command")
    old = picked.get(role)
    if app:
        claimed = sections(read(files[app][0])).get("Desktop Entry", {}).get("MimeType", "").split(";")
        kinds = [k for k in job["types"] if k in claimed]
        before = dict(old["before"]) if old else {}
        had = mime_lines(kinds)
        for kind in kinds:
            before.setdefault(kind, [had[p].get(kind) for p in PARTS])
        picked[role] = {"app": app, "before": before, "command": old["command"] if old else command}
        # The way back is on the disk before anything changes
        write(CHOICE, json.dumps({"format": 1, "roles": picked}, indent=2) + "\n")
        if kinds:
            set_default(app, kinds)
    elif old:
        now = mime_lines(list(old["before"]))[PARTS[0]]
        # A type that the user gave to another program since then stays there
        ours = [k for k in old["before"] if now.get(k, "").split(";")[0] == f"{old['app']}.desktop"]
        mime_lines(ours, {p: {k: old["before"][k][i] for k in ours} for i, p in enumerate(PARTS)})
        del picked[role]
        write(CHOICE, json.dumps({"format": 1, "roles": picked}, indent=2) + "\n")
    refresh_names()


def set_default(app, kinds):
    if not APP.match(app) or app not in entries() or not kinds or not all(TYPE.match(k) for k in kinds):
        raise ValueError("not an app or a type")
    for kind in kinds:
        subprocess.run(["gio", "mime", kind, f"{app}.desktop"], check=True, stdout=subprocess.DEVNULL, timeout=10)


def modules_roots():
    here = Path(__file__).resolve()
    return filter(None, [os.environ.get("MUDA_MODULES_ROOT") or "", *(p / "modules" for p in here.parents[2:5])])


def startup_engine():
    for root in modules_roots():
        path = Path(root) / "task-manager/monitor.py"
        if path.is_file():
            spec = importlib.util.spec_from_file_location("muda_monitor", path)
            engine = importlib.util.module_from_spec(spec)
            spec.loader.exec_module(engine)
            return engine
    return None


def main(args):
    sys.dont_write_bytecode = True
    if args == ["info"]:
        return info()
    if args == ["roles"]:
        return info(quick=True)
    if args[:1] == ["default"] and len(args) >= 3:
        set_default(args[1], args[2:])
        return info()
    if args[:1] == ["role"] and len(args) in (2, 3, 4):
        set_role(*args[1:])
        return info()
    if args[:1] == ["startup"] and len(args) in (1, 3):
        engine = startup_engine()
        if engine and len(args) == 3:
            engine.set_startup(args[1], args[2] == "on")
        return engine.startup() if engine else None
    raise ValueError(__doc__)


if __name__ == "__main__":
    try:
        print(json.dumps(main(sys.argv[1:]), separators=(",", ":")))
    except (ValueError, OSError, subprocess.SubprocessError) as error:
        raise SystemExit(f"apps: {error}")
