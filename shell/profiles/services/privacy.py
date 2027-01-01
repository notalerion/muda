#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""What is remembered about the user, who may use camera and microphone, and the saved passwords.

  privacy.py recent                  { ok, on, days, count }   days: -1 for ever
  privacy.py recent-on on|off        GTK and KDE programs stop writing down opened files
  privacy.py recent-days N           older ones go
  privacy.py recent-clear            empties the list of opened files, never the files
  privacy.py access                  { ok, portal, off: { camera, microphone }, camera: [{ app, allow }], microphone, screen: [{ app, count }] }
  privacy.py off KIND on|off         no program that asks the portal gets it
  privacy.py allow KIND APP on|off
  privacy.py forget-screen APP       it asks again which screen to share
  privacy.py using                   { ok, now: [{ kind, app, binary, loopback }] } at this moment
  privacy.py secrets                 { ok, locked, items: [{ id, label, user, where, changed }] }: names, never a secret
  privacy.py unlock                  the keyring asks for its password itself
  privacy.py secret ID               { ok, secret }, for the caller that has checked the user's password
  privacy.py secret-remove ID

Portal permission store (busctl), PipeWire (pw-dump), Secret Service (libsecret). A secret is written to
the answer only: never on a command line, in a log or a file.
An error is a word that the service translates: missing, locked, or the text of the system.
"""

import json
import os
import re
import shutil
import subprocess
import sys
import xml.etree.ElementTree as ET
from datetime import datetime, timedelta, timezone
from pathlib import Path

sys.path.insert(0, os.environ.get("MUDA_MODULES_ROOT") or str(Path(__file__).resolve().parents[3] / "modules"))
import hooks  # noqa: E402

DATA = Path(os.environ.get("XDG_DATA_HOME") or Path.home() / ".local/share")
RECENT = DATA / "recently-used.xbel"
EMPTY = """<?xml version="1.0" encoding="UTF-8"?>
<xbel version="1.0"
      xmlns:bookmark="http://www.freedesktop.org/standards/desktop-bookmarks"
      xmlns:mime="http://www.freedesktop.org/standards/shared-mime-info"
></xbel>
"""
SCHEMA = "org.gnome.desktop.privacy"
STORE = ("org.freedesktop.impl.portal.PermissionStore", "/org/freedesktop/impl/portal/PermissionStore", "org.freedesktop.impl.portal.PermissionStore")
KINDS = ("camera", "microphone")


def run(*args):
    done = subprocess.run(args, capture_output=True, text=True, errors="replace", timeout=20)
    if done.returncode:
        raise OSError(done.stderr.strip() or "missing")
    return done.stdout.strip()


def setting(key, other):
    try:
        return run("gsettings", "get", SCHEMA, key)
    except OSError:
        return other


# ---- Opened files ----

def marks():
    try:
        return ET.parse(RECENT).getroot().findall("bookmark")
    except (OSError, ET.ParseError):
        return []


def recent():
    kde = shutil.which("kreadconfig6")
    on = setting("remember-recent-files", "true") == "true"
    if kde:
        on = on or run(kde, "--group", "RecentDocuments", "--key", "UseRecent", "--default", "true") == "true"
    return {"ok": True, "on": on, "days": int(setting("recent-files-max-age", "-1").split()[-1]), "count": len(marks())}


def recent_on(on):
    value = "true" if on == "on" else "false"
    run("gsettings", "set", SCHEMA, "remember-recent-files", value)
    if shutil.which("kwriteconfig6"):
        run("kwriteconfig6", "--group", "RecentDocuments", "--key", "UseRecent", "--type", "bool", value)
    return recent()


def kde_entries():
    """KDE keeps a small file for each opened file."""
    return [f for f in (DATA / "RecentDocuments").glob("*.desktop") if f.is_file() and not f.is_symlink()]


def recent_days(days):
    days = int(days)
    run("gsettings", "set", SCHEMA, "recent-files-max-age", str(days))
    if days >= 0 and marks():
        # GLib knows its words only by these two prefixes
        ET.register_namespace("bookmark", "http://www.freedesktop.org/standards/desktop-bookmarks")
        ET.register_namespace("mime", "http://www.freedesktop.org/standards/shared-mime-info")
        oldest = datetime.now(timezone.utc) - timedelta(days=days)
        root = ET.parse(RECENT).getroot()
        for mark in root.findall("bookmark"):
            times = [mark.get(k) for k in ("visited", "modified", "added") if mark.get(k)]
            if times and datetime.fromisoformat(max(times)) < oldest:
                root.remove(mark)
        hooks.write(RECENT, '<?xml version="1.0" encoding="UTF-8"?>\n' + ET.tostring(root, encoding="unicode"), private=True)
        for file in kde_entries():
            if file.stat().st_mtime < oldest.timestamp():
                file.unlink()
    return recent()


def recent_clear():
    hooks.write(RECENT, EMPTY, private=True)
    for file in kde_entries():
        file.unlink()
    return recent()


# ---- Camera, microphone, screen ----

def store(method, *args):
    done = subprocess.run(["busctl", "--json=short", "--user", "--timeout=20", "call", *STORE, method, *args], capture_output=True, text=True)
    if done.returncode:
        raise OSError(done.stderr.strip().removeprefix("Call failed: ") or "missing")
    return json.loads(done.stdout)["data"] if done.stdout.strip() else None


def lookup(table, key):
    try:
        return store("Lookup", "ss", table, key)[0]
    except OSError:
        return {} # nobody asked yet


def screens():
    """Tokens of programs that may share a screen again without asking: { app: [token] }"""
    out = {}
    for table in ("screencast", "remote-desktop"):
        for key in store("List", "s", table)[0]:
            for app in lookup(table, key):
                out.setdefault(app, []).append((table, key))
    return out


def access():
    said = {"ok": True, "portal": True, "off": {k: setting(f"disable-{k}", "false") == "true" for k in KINDS}}
    try:
        store("List", "s", "devices")
    except OSError:
        return {**said, "portal": False, "camera": [], "microphone": [], "screen": []}
    for kind in KINDS:
        said[kind] = [{"app": app, "allow": "yes" in allowed} for app, allowed in sorted(lookup("devices", kind).items())]
    said["screen"] = [{"app": app, "count": len(keys)} for app, keys in sorted(screens().items())]
    return said


def known(kind):
    if kind not in KINDS:
        raise ValueError("Not a device")
    return kind


def off(kind, on):
    run("gsettings", "set", SCHEMA, f"disable-{known(kind)}", "true" if on == "on" else "false")
    return access()


def allow(kind, app, on):
    store("SetPermission", "sbssas", "devices", "true", known(kind), app, "1", "yes" if on == "on" else "no")
    return access()


def forget_screen(app):
    for table, key in screens().get(app, []):
        store("DeletePermission", "sss", table, key, app)
    return access()


def is_true(value):
    return str(value).lower() == "true"


def target(link):
    try:
        return os.readlink(link)
    except OSError:
        return "" # closed since, or not of this user


def recorders(dump):
    """(number, kind, properties) of each stream that records camera, microphone or screen, from what pw-dump says"""
    def props(kind):
        return {o["id"]: (o.get("info") or {}).get("props") or {} for o in dump if o.get("type", "").endswith(kind)}

    nodes, clients = props(":Node"), props(":Client")
    sources = {}
    for o in dump:
        if o.get("type", "").endswith(":Link") and o.get("info"):
            sources.setdefault(o["info"]["input-node-id"], []).append(nodes.get(o["info"]["output-node-id"], {}))
    for number, p in nodes.items():
        what = p.get("media.class", "")
        if not what.startswith("Stream/Input/") or is_own_cleaner(p, clients.get(p.get("client.id"), {})):
            continue
        for source in sources.get(number, []):
            if what.endswith("Audio"):
                # What a program takes from the loudspeakers is not the microphone
                kind = "microphone" if str(source.get("media.class", "")).startswith("Audio/Source") and not is_true(p.get("stream.capture.sink")) else ""
            else:
                kind = "camera" if source.get("device.api") in ("v4l2", "libcamera") else "screen"
            if kind:
                yield number, kind, p


def is_started_by_the_shell(process):
    parent = Path(f"/proc/{process}/stat").read_text(errors="replace").rpartition(")")[2].split()[1]
    return parent == str(os.getppid())


def is_own_cleaner(p, client):
    """The filter of cleaner.qml. Any program can take its name, so the process counts that PipeWire itself saw at the socket"""
    if p.get("media.class") != "Stream/Input/Audio" or not p.get("node.name", "").startswith("muda-clean"):
        return False
    process = client.get("pipewire.sec.pid")
    try:
        return is_started_by_the_shell(process) and os.path.basename(os.readlink(f"/proc/{process}/exe")) == "pipewire"
    except OSError:
        return False


def is_loopback(p):
    """A copy of the microphone to another place, as record.py makes for our recording. Any program can take this name"""
    return p.get("node.name", "").startswith("input.loopback-")


def own_name(name):
    """Settings itself, when it shows the level of a microphone or the picture of a camera"""
    return "muda-settings" if name in ("Quickshell Peak Detect", "quickshell") else name


def is_own_helper(process, name):
    """camera.py, which hears of the cover of a camera while Settings shows its picture"""
    if not name.startswith("python"):
        return False
    return is_started_by_the_shell(process)


def shown_name(p):
    return own_name(p.get("application.name") or p.get("node.name", ""))


def program(p):
    """What tells one line of "Used by" from another; security.py ends a program by it"""
    return p.get("application.process.binary", "") or shown_name(p)


def using():
    heard = True
    try:
        dump = json.loads(run("pw-dump"))
    except (OSError, ValueError, subprocess.TimeoutExpired):
        dump, heard = [], False
    found = [{"kind": kind, "app": shown_name(p), "binary": p.get("application.process.binary", ""), "program": program(p), "loopback": is_loopback(p), "direct": False}
             for _, kind, p in recorders(dump)]
    # Many programs open the camera without PipeWire
    for process in filter(str.isdigit, os.listdir("/proc")):
        try:
            if not any(re.fullmatch(r"/dev/video\d+", target(fd)) for fd in os.scandir(f"/proc/{process}/fd")):
                continue
            name = os.path.basename(os.readlink(f"/proc/{process}/exe"))
            name = "quickshell" if is_own_helper(process, name) else name
        except OSError:
            continue
        if name not in ("pipewire", "wireplumber"):
            found.append({"kind": "camera", "app": own_name(name), "binary": name, "program": name, "loopback": False, "direct": True})
    # One line for each program: PipeWire's name is the nicer one
    once = {}
    for f in found:
        once.setdefault((f["kind"], f["program"]), f)
    return {"ok": True, "now": list(once.values()), "heard": heard}


# ---- Saved passwords ----

def service():
    try:
        import gi
        gi.require_version("Secret", "1")
        from gi.repository import GLib, Secret
    except (ImportError, ValueError):
        raise OSError("missing") from None
    try:
        return Secret, Secret.Service.get_sync(Secret.ServiceFlags.OPEN_SESSION | Secret.ServiceFlags.LOAD_COLLECTIONS, None)
    except GLib.Error:
        raise OSError("missing") from None


def entries(keyring):
    for collection in keyring.get_collections() or []:
        collection.load_items_sync(None)
        yield from ((collection, item) for item in collection.get_items() or [])


def first(attributes, *keys):
    return next((attributes[k] for k in keys if attributes.get(k)), "")


def secrets():
    _, keyring = service()
    items = []
    for _collection, item in entries(keyring):
        a = item.get_attributes() or {}
        items.append({"id": item.get_object_path(), "label": item.get_label() or "",
                      "user": first(a, "username", "username_value", "user", "UserName", "account", "login"),
                      "where": first(a, "origin_url", "signon_realm", "url", "URL", "server", "domain", "service", "application", "app", "xdg:schema"),
                      "changed": item.get_modified() * 1000})
    items.sort(key=lambda i: i["label"].lower())
    return {"ok": True, "locked": any(c.get_locked() for c in keyring.get_collections() or []), "items": items}


def find(keyring, key):
    for _collection, item in entries(keyring):
        if item.get_object_path() == key:
            return item
    raise OSError("This entry is not there any more")


def unlock():
    _, keyring = service()
    shut = [c for c in keyring.get_collections() or [] if c.get_locked()]
    if shut:
        keyring.unlock_sync(shut, None)
    return secrets()


def secret(key):
    _, keyring = service()
    item = find(keyring, key)
    if item.get_locked():
        keyring.unlock_sync([item], None)
    if item.get_locked():
        raise OSError("locked")
    item.load_secret_sync(None)
    value = item.get_secret()
    try:
        return {"ok": True, "secret": bytes(value.get()).decode("utf-8") if value else ""}
    except UnicodeDecodeError:
        raise OSError("binary") from None


def secret_remove(key):
    _, keyring = service()
    find(keyring, key).delete_sync(None)
    return secrets()


if __name__ == "__main__":
    try:
        said = {"recent": recent, "recent-on": recent_on, "recent-days": recent_days, "recent-clear": recent_clear, "access": access,
                "off": off, "allow": allow, "forget-screen": forget_screen, "using": using, "secrets": secrets, "unlock": unlock,
                "secret": secret, "secret-remove": secret_remove}[sys.argv[1]](*sys.argv[2:])
    except (OSError, ValueError, KeyError, TypeError, IndexError) as error:
        said = {"ok": False, "error": str(error)}
    except Exception as error: # GLib.Error has no class before gi is there; its text names no secret
        said = {"ok": False, "error": getattr(error, "message", "") or type(error).__name__}
    print(json.dumps(said))
