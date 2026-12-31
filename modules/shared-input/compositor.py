# SPDX-License-Identifier: GPL-3.0-or-later
# From: modules/shared-input/companion.py, its part of this subject
"""Whether the compositor of this session answers, and a sign when another one has started."""

import ctypes
import os
import re
import selectors
import socket

import config


def hypr_runtime_dir(runtime=None):
    override = os.environ.get("SHARED_INPUT_HYPR_DIR")
    if override:
        return override
    return os.path.join(runtime or config.runtime_dir(), "hypr")


def systemd_user_env():
    """Read KEY=VALUE pairs from `systemctl --user show-environment` when available."""
    if not config.have("systemctl"):
        return {}
    code, out = config.run_cmd(["systemctl", "--user", "show-environment"], 3)
    if code != 0 or not out:
        return {}
    parsed = {}
    for line in out.splitlines():
        if "=" not in line:
            continue
        k, _, v = line.partition("=")
        k = k.strip()
        v = v.strip()
        if len(v) >= 2 and v[0] == v[-1] and v[0] in ('"', "'"):
            v = v[1:-1]
        if k:
            parsed[k] = v
    return parsed


def probe_hypr_socket(sock_path, timeout=None):
    """Connect to Hyprland's .socket.sock, send j/version, and require a non-empty reply."""
    wait = float(os.environ.get("SHARED_INPUT_COMPOSITOR_TIMEOUT") or (0.5 if timeout is None else timeout))
    if not os.path.exists(sock_path):
        return False, "missing compositor socket %s" % sock_path
    try:
        with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as s:
            s.settimeout(wait)
            s.connect(sock_path)
            s.sendall(b"j/version")
            reply = s.recv(256)
    except OSError as e:
        return False, "compositor socket %s did not answer: %s" % (sock_path, e)
    if not reply:
        return False, "compositor socket %s closed without reply" % sock_path
    return True, "ok"


def probe_wayland_socket(wl_display, runtime=None, timeout=None):
    """Verify a Wayland display socket accepts a local stream connection."""
    wait = float(os.environ.get("SHARED_INPUT_COMPOSITOR_TIMEOUT") or (0.5 if timeout is None else timeout))
    rt = runtime or config.runtime_dir()
    sock_path = wl_display if os.path.isabs(wl_display) else os.path.join(rt, wl_display)
    if not os.path.exists(sock_path):
        return False, "missing Wayland socket %s" % sock_path
    try:
        with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as s:
            s.settimeout(wait)
            s.connect(sock_path)
    except OSError as e:
        return False, "Wayland socket %s did not answer: %s" % (sock_path, e)
    return True, sock_path


def is_wayland_session(env=None, runtime=None, hypr_dir=None):
    """True when running in (or configured for) a Wayland / Hyprland session."""
    e = os.environ if env is None else env
    st = (e.get("XDG_SESSION_TYPE") or "").strip().lower()
    if st == "wayland":
        return True
    if e.get("WAYLAND_DISPLAY") or e.get("HYPRLAND_INSTANCE_SIGNATURE"):
        return True
    hdir = hypr_dir or hypr_runtime_dir(runtime)
    return os.path.isdir(hdir)


def compositor_status(env=None, hypr_dir=None, runtime=None, use_systemctl=True, timeout=None):
    """Verify the compositor socket of the current session answers.

    Checks systemd user environment (if enabled), current process environment, and answering
    Hyprland instances under $XDG_RUNTIME_DIR/hypr/<sig>/.socket.sock (newest mtime first),
    falling back to $WAYLAND_DISPLAY for non-Hyprland Wayland compositors.
    """
    e = dict(os.environ if env is None else env)
    rt = runtime or e.get("XDG_RUNTIME_DIR") or config.runtime_dir()
    hdir = hypr_dir or e.get("SHARED_INPUT_HYPR_DIR") or os.path.join(rt, "hypr")
    sys_env = systemd_user_env() if use_systemctl else {}

    wl_disp = (sys_env.get("WAYLAND_DISPLAY") or e.get("WAYLAND_DISPLAY") or "").strip()

    candidates = []
    for sig in (sys_env.get("HYPRLAND_INSTANCE_SIGNATURE"), e.get("HYPRLAND_INSTANCE_SIGNATURE")):
        s_clean = (sig or "").strip()
        if s_clean and "/" not in s_clean and s_clean not in (".", "..") and s_clean not in candidates:
            candidates.append(s_clean)

    discovered = []
    try:
        for entry in os.scandir(hdir):
            if not entry.is_dir(follow_symlinks=False):
                continue
            sp = os.path.join(entry.path, ".socket.sock")
            try:
                st = os.stat(sp)
            except OSError:
                continue
            discovered.append((st.st_mtime, entry.name))
    except OSError:
        pass
    for _mtime, name in sorted(discovered, reverse=True):
        if name not in candidates:
            candidates.append(name)

    first_err = None
    first_sig = candidates[0] if candidates else None
    first_sock = os.path.join(hdir, first_sig, ".socket.sock") if first_sig else None

    for sig in candidates:
        sock_path = os.path.join(hdir, sig, ".socket.sock")
        ok, msg = probe_hypr_socket(sock_path, timeout=timeout)
        if not ok:
            if first_err is None:
                first_err = msg
            continue
        if wl_disp:
            wl_ok, wl_msg = probe_wayland_socket(wl_disp, runtime=rt, timeout=timeout)
            if not wl_ok:
                # If a fresh Wayland socket exists in rt after compositor restart, accept an answering one.
                alt_wl = None
                try:
                    for name in sorted(os.listdir(rt)):
                        if re.match(r"^wayland-\d+$", name) and probe_wayland_socket(name, runtime=rt, timeout=timeout)[0]:
                            alt_wl = name
                            break
                except OSError:
                    pass
                if alt_wl is None:
                    return {
                        "ok": False,
                        "backend": "hyprland",
                        "signature": sig,
                        "socket": sock_path,
                        "waylandDisplay": wl_disp,
                        "message": wl_msg,
                    }
                wl_disp = alt_wl
        return {
            "ok": True,
            "backend": "hyprland",
            "signature": sig,
            "socket": sock_path,
            "waylandDisplay": wl_disp or None,
            "message": "ok",
        }

    if first_sig is not None or os.path.isdir(hdir):
        return {
            "ok": False,
            "backend": "hyprland",
            "signature": first_sig,
            "socket": first_sock,
            "waylandDisplay": wl_disp or None,
            "message": first_err or ("no answering Hyprland compositor socket in %s" % hdir),
        }

    if wl_disp:
        wl_ok, wl_info = probe_wayland_socket(wl_disp, runtime=rt, timeout=timeout)
        if wl_ok:
            return {
                "ok": True,
                "backend": "wayland",
                "signature": None,
                "socket": wl_info,
                "waylandDisplay": wl_disp,
                "message": "ok",
            }
        return {
            "ok": False,
            "backend": "wayland",
            "signature": None,
            "socket": None,
            "waylandDisplay": wl_disp,
            "message": wl_info,
        }

    return {
        "ok": False,
        "backend": None,
        "signature": None,
        "socket": None,
        "waylandDisplay": None,
        "message": "no active compositor socket in current session",
    }


def do_check_compositor():
    st = compositor_status()
    return st, (0 if st["ok"] else 1)


IN_NONBLOCK = 0x800
IN_CLOEXEC = 0x80000
IN_COMES_AND_GOES = 0x100 | 0x200 | 0x40 | 0x80 | 0x400


class HyprDirWatcher:
    """Hyprland makes a folder for each session: inotify says when one comes or goes."""

    def __init__(self):
        self.fd = None
        self.watched = {}
        self.libc = ctypes.CDLL(None, use_errno=True)

    def open(self, sel, *folders):
        if self.fd is None:
            fd = self.libc.inotify_init1(IN_NONBLOCK | IN_CLOEXEC)
            if fd < 0:
                return
            self.fd = fd
            sel.register(fd, selectors.EVENT_READ, "hypr")
        self.refresh(*folders)

    def refresh(self, *folders):
        for folder in folders:
            if folder not in self.watched and os.path.isdir(folder):
                watch = self.libc.inotify_add_watch(self.fd, os.fsencode(folder), IN_COMES_AND_GOES)
                if watch >= 0:
                    self.watched[folder] = watch

    def drain(self):
        got = False
        while True:
            try:
                got = bool(os.read(self.fd, 4096)) or got
            except OSError:
                return got

    def close(self, sel):
        if self.fd is None:
            return
        sel.unregister(self.fd)
        os.close(self.fd)
        self.fd = None
        self.watched.clear()


def wayland_env(runtime=None, comp_status=None):
    env = dict(os.environ)
    rt = runtime or config.runtime_dir()
    if comp_status and comp_status.get("signature"):
        env["HYPRLAND_INSTANCE_SIGNATURE"] = comp_status["signature"]
    if comp_status and comp_status.get("waylandDisplay"):
        env["WAYLAND_DISPLAY"] = comp_status["waylandDisplay"]
    cur_wl = env.get("WAYLAND_DISPLAY")
    if not cur_wl or not probe_wayland_socket(cur_wl, runtime=rt)[0]:
        try:
            socks = sorted(n for n in os.listdir(rt) if re.match(r"^wayland-\d+$", n))
        except OSError:
            socks = []
        for name in socks:
            if probe_wayland_socket(name, runtime=rt)[0]:
                env["WAYLAND_DISPLAY"] = name
                break
        else:
            if not cur_wl and socks:
                env["WAYLAND_DISPLAY"] = socks[0]
    return env
