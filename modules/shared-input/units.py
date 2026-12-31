# SPDX-License-Identifier: GPL-3.0-or-later
# From: modules/shared-input/shared_input.py, its part of this subject
"""Switching on and off: our two systemd units, the config of lan-mouse, and what of it we started."""

import json
import os
import shutil
import signal

import compositor
import config

FOREIGN_LAN_UNIT = "lan-mouse.service"
UNIT_HEADER = "# Managed by muda shared-input"
LAN_MOUSE_BIN = os.environ.get("SHARED_INPUT_LAN_MOUSE_BIN", "/usr/bin/lan-mouse")


def _ctl(*words, wait=10):
    return config.run_cmd(["systemctl", "--user", *words], wait)


def systemd_user_dir():
    return os.path.join(config.xdg_config_home(), "systemd", "user")


def unit_file_path(unit):
    return os.path.join(systemd_user_dir(), unit)


def started_marker_path(cfg_path=None):
    base = os.path.dirname(os.path.abspath(config.module_config_path(cfg_path)))
    return os.path.join(base, ".shared-input-started")


def _systemd_quote(path):
    return '"' + str(path).replace("\\", "\\\\").replace('"', '\\"') + '"'


def render_lan_unit():
    mod_dir = os.path.dirname(os.path.abspath(__file__))
    cli = _systemd_quote(os.path.join(mod_dir, "shared_input.py"))
    lm_bin = _systemd_quote(shutil.which("lan-mouse") or LAN_MOUSE_BIN)
    return "\n".join(
        [
            UNIT_HEADER,
            "# SPDX-License-Identifier: GPL-3.0-or-later",
            "[Unit]",
            "Description=lan-mouse keyboard and mouse sharing (muda shared-input)",
            "Documentation=man:lan-mouse(1)",
            "PartOf=graphical-session.target",
            "After=graphical-session.target",
            "Wants=%s" % config.COMPANION_UNIT,
            "StartLimitIntervalSec=0",
            "",
            "[Service]",
            "ExecCondition=/usr/bin/python3 -I %s is-enabled" % cli,
            "ExecStartPre=/usr/bin/python3 -I %s check-compositor" % cli,
            "ExecStartPre=/usr/bin/python3 -I %s sync" % cli,
            "ExecStart=%s daemon" % lm_bin,
            "Environment=XDG_SESSION_TYPE=wayland",
            "Restart=on-failure",
            "RestartSec=3",
            "RestartSteps=5",
            "RestartMaxDelaySec=300",
            "",
            "[Install]",
            "WantedBy=graphical-session.target",
            "",
        ]
    )


def render_companion_unit():
    mod_dir = os.path.dirname(os.path.abspath(__file__))
    cli = _systemd_quote(os.path.join(mod_dir, "shared_input.py"))
    comp = _systemd_quote(os.path.join(mod_dir, "companion.py"))
    return "\n".join(
        [
            UNIT_HEADER,
            "# SPDX-License-Identifier: GPL-3.0-or-later",
            "[Unit]",
            "Description=muda shared-input companion (clipboard, portal revive, announce, held-key guard)",
            "PartOf=%s" % config.LAN_UNIT,
            "BindsTo=%s" % config.LAN_UNIT,
            "After=%s graphical-session.target" % config.LAN_UNIT,
            "StartLimitIntervalSec=0",
            "",
            "[Service]",
            "ExecCondition=/usr/bin/python3 -I %s is-enabled" % cli,
            "ExecStartPre=/usr/bin/python3 -I %s check-compositor" % cli,
            "ExecStart=/usr/bin/python3 -I %s run" % comp,
            "ExecReload=/bin/kill -HUP $MAINPID",
            "ExecStopPost=/usr/bin/python3 -I %s reset" % comp,
            "Restart=on-failure",
            "RestartSec=3",
            "RestartSteps=5",
            "RestartMaxDelaySec=300",
            "Nice=10",
            "",
        ]
    )


def _is_managed_unit_file(path):
    try:
        with open(path, "r", encoding="utf-8") as f:
            return f.readline().strip() == UNIT_HEADER
    except OSError:
        return False


def units_installed():
    return _is_managed_unit_file(unit_file_path(config.LAN_UNIT)) and _is_managed_unit_file(unit_file_path(config.COMPANION_UNIT))


def install_units():
    """Install muda's own systemd user units; returns True when any unit file changed."""
    changed = False
    for unit, content in ((config.LAN_UNIT, render_lan_unit()), (config.COMPANION_UNIT, render_companion_unit())):
        path = unit_file_path(unit)
        if os.path.exists(path):
            if not _is_managed_unit_file(path):
                raise OSError("refusing to overwrite unmanaged systemd unit %s" % path)
            try:
                with open(path, "r", encoding="utf-8") as f:
                    if f.read() == content:
                        continue
            except OSError:
                pass
        config.write_atomic(path, content, mode=0o644)
        changed = True
    if changed and config.have("systemctl"):
        _ctl("daemon-reload")
    return changed


def remove_units():
    """Remove only muda's own managed systemd user units."""
    removed = False
    for unit in (config.LAN_UNIT, config.COMPANION_UNIT):
        path = unit_file_path(unit)
        if _is_managed_unit_file(path):
            try:
                os.unlink(path)
                removed = True
            except OSError:
                pass
    if removed and config.have("systemctl"):
        _ctl("daemon-reload")
    return removed


def is_started_by_muda(cfg_path=None):
    return os.path.isfile(started_marker_path(cfg_path))


def _mark_started(cfg_path=None):
    config.write_atomic(
        started_marker_path(cfg_path),
        json.dumps({"units": [config.LAN_UNIT, config.COMPANION_UNIT]}, separators=(",", ":")) + "\n",
        mode=0o600,
    )


def _clear_started(cfg_path=None):
    try:
        os.unlink(started_marker_path(cfg_path))
    except OSError:
        pass


def foreign_lan_mouse_running():
    """True when an unmanaged user lan-mouse.service is already active."""
    if not config.have("systemctl"):
        return False
    return unit_state(FOREIGN_LAN_UNIT)[1]


def unit_state(unit=config.LAN_UNIT):
    if not config.have("systemctl"):
        return False, False
    enabled = _ctl("is-enabled", unit)[0] == 0
    active = _ctl("is-active", unit)[0] == 0
    return enabled, active


def signal_companion(sig):
    try:
        with open(config.companion_pid_path(), "r", encoding="utf-8") as f:
            pid = int(f.read().strip())
        with open("/proc/%d/cmdline" % pid, "rb") as f:
            cmd = f.read().split(b"\0")
    except (OSError, ValueError):
        return False
    if pid == os.getpid() or not any(c.endswith(b"companion.py") for c in cmd) or b"run" not in cmd:
        return False
    try:
        os.kill(pid, sig)
        return True
    except OSError:
        return False


def do_sync(cfg_path=None):
    """Ensure lan-mouse/config.toml matches shared-input.toml before lan-mouse starts."""
    mpath = config.module_config_path(cfg_path)
    if not os.path.exists(mpath):
        return {"ok": True, "message": "no shared-input.toml: left alone", "changed": False}, 0
    try:
        s = config.load_settings(cfg_path)
    except config.Invalid as e:
        return {"ok": False, "message": "invalid shared-input.toml: %s" % e, "changed": False}, 1

    fail_code = 1 if s["enabled"] else 0
    lpath = config.lan_mouse_config_path()
    managed, keep, cur, err = config.check_lan_mouse_managed()
    if not managed:
        if cur is not None:
            return {
                "ok": True,
                "message": "lan-mouse config.toml has unmanaged content: left alone",
                "changed": False,
            }, 0
        return {"ok": False, "message": err, "changed": False}, fail_code

    config.ensure_private_mode(mpath)
    config.ensure_private_mode(config.pem_path())
    want = config.render_lan_mouse_config(s, keep)
    if config.says_the_same(want, cur):
        config.ensure_private_mode(lpath)
        return {"ok": True, "message": "config matches", "changed": False}, 0
    try:
        config.write_atomic(lpath, want)
    except OSError as e:
        return {"ok": False, "message": "cannot write %s: %s" % (lpath, e), "changed": False}, fail_code
    return {"ok": True, "message": "config synchronized (role %s)" % config.effective_role(s["role"]), "changed": True}, 0


def do_apply(cfg_path=None, restart=True):
    try:
        s = config.load_settings(cfg_path)
    except config.Invalid as e:
        return {"ok": False, "message": str(e)}, 2

    managed, keep, cur, err = config.check_lan_mouse_managed()
    if not managed:
        return {"ok": False, "message": err}, 1

    config.ensure_private_mode(config.module_config_path(cfg_path))
    config.ensure_private_mode(config.pem_path())
    want_lm = config.render_lan_mouse_config(s, keep)
    lm_changed = not config.says_the_same(want_lm, cur)
    if lm_changed:
        try:
            config.write_atomic(config.lan_mouse_config_path(), want_lm)
        except OSError as e:
            return {"ok": False, "message": "cannot write %s: %s" % (config.lan_mouse_config_path(), e)}, 1
    else:
        config.ensure_private_mode(config.lan_mouse_config_path())

    reloaded = signal_companion(signal.SIGHUP)
    restarted = False
    if restart and config.have("systemctl"):
        _, active = unit_state(config.LAN_UNIT)
        if active:
            if not s["enabled"]:
                code, out = _ctl("stop", config.LAN_UNIT, wait=20)
                if code != 0:
                    return {"ok": False, "message": "config written, systemctl stop failed: %s" % out.strip()[:200]}, 1
                restarted = True
            elif lm_changed:
                code, out = _ctl("restart", config.LAN_UNIT, wait=20)
                if code != 0:
                    return {"ok": False, "message": "config written, systemctl restart failed: %s" % out.strip()[:200]}, 1
                restarted = True
    return {"ok": True, "message": "applied", "restarted": restarted, "companionReloaded": reloaded}, 0


def do_set(settings, cfg_path=None, restart=True):
    if not isinstance(settings, dict):
        return {"ok": False, "message": "settings must be a table/object"}, 2
    try:
        base = config.load_settings(cfg_path)
    except config.Invalid:
        base = dict(config.DEFAULT_SETTINGS, peers=[])
    merged = dict(base, **config.one_name(settings))
    try:
        s = config.validate(merged)
    except config.Invalid as e:
        return {"ok": False, "message": str(e)}, 2
    managed, _keep, _cur, err = config.check_lan_mouse_managed()
    if not managed:
        return {"ok": False, "message": err}, 1
    mpath = config.module_config_path(cfg_path)
    try:
        config.write_atomic(mpath, config.render_module_config(s))
    except OSError as e:
        return {"ok": False, "message": "cannot write %s: %s" % (mpath, e)}, 1
    return do_apply(cfg_path=cfg_path, restart=restart)


def do_on(cfg_path=None, verify_active=False, require_compositor=True):
    if not (config.have("lan-mouse") or os.path.exists(LAN_MOUSE_BIN)):
        return {"ok": False, "message": "lan-mouse binary not found"}, 1
    if not config.have("systemctl"):
        return {"ok": False, "message": "systemctl not found"}, 1
    if foreign_lan_mouse_running():
        return {"ok": False, "message": "refusing to start while unmanaged %s is active" % FOREIGN_LAN_UNIT}, 1
    try:
        s = config.load_settings(cfg_path)
    except config.Invalid as e:
        return {"ok": False, "message": str(e)}, 2

    confirmed = [p for p in s.get("peers", []) if p.get("confirmed") is True]
    if not confirmed:
        return {"ok": False, "message": "no confirmed peer configured in shared-input.toml"}, 1

    managed, keep, cur, err = config.check_lan_mouse_managed()
    if not managed:
        return {"ok": False, "message": err}, 1

    if require_compositor:
        comp = compositor.compositor_status()
        if not comp["ok"]:
            return {"ok": False, "message": comp["message"]}, 1

    was_enabled = bool(s.get("enabled"))
    _, lan_was_active = unit_state(config.LAN_UNIT)
    _, comp_was_active = unit_state(config.COMPANION_UNIT)
    had_units = units_installed()

    s["enabled"] = True
    want_lm = config.render_lan_mouse_config(s, keep)
    lm_changed = not config.says_the_same(want_lm, cur)

    try:
        units_changed = install_units()
    except OSError as e:
        return {"ok": False, "message": str(e)}, 1

    res, code = do_set(s, cfg_path=cfg_path, restart=False)
    if not res["ok"]:
        if not had_units and not lan_was_active:
            remove_units()
        return res, code

    def _revert_on_failure():
        if not was_enabled and not lan_was_active:
            s_rev = dict(s, enabled=False)
            do_set(s_rev, cfg_path=cfg_path, restart=False)
            if not had_units:
                remove_units()
            _clear_started(cfg_path)

    restarted = False
    if not lan_was_active:
        code, err = _ctl("enable", "--now", config.LAN_UNIT, wait=20)
        if code != 0:
            _revert_on_failure()
            return {"ok": False, "message": err.strip()[:300] or "systemctl enable failed"}, 1
    elif lm_changed or units_changed:
        code, err = _ctl("restart", config.LAN_UNIT, wait=20)
        if code != 0:
            return {"ok": False, "message": err.strip()[:300] or "systemctl restart failed"}, 1
        restarted = True

    if not unit_state(config.COMPANION_UNIT)[1]:
        _ctl("start", config.COMPANION_UNIT)
    elif comp_was_active and not restarted:
        signal_companion(signal.SIGHUP)

    if verify_active:
        inactive = [u for u in (config.LAN_UNIT, config.COMPANION_UNIT) if not unit_state(u)[1]]
        if inactive:
            _revert_on_failure()
            return {"ok": False, "message": "%s is not active after start" % ", ".join(inactive)}, 1

    _mark_started(cfg_path)
    return {"ok": True, "message": "on", "restarted": restarted}, 0


def do_off(cfg_path=None, verify_inactive=False, only_if_started=False):
    """Stop muda's own shared-input units, never touching a user's unmanaged lan-mouse.service."""
    if only_if_started and not is_started_by_muda(cfg_path) and not units_installed():
        return {"ok": True, "stopped": False, "skipped": True, "message": "not started by muda"}, 0

    stop_err = None
    if config.have("systemctl"):
        code, err = _ctl("disable", "--now", config.LAN_UNIT, wait=20)
        if code != 0:
            stop_err = err.strip()[:300] or "systemctl disable failed"
        _ctl("stop", config.COMPANION_UNIT)
    elif verify_inactive:
        stop_err = "systemctl not found"

    still_active = []
    if verify_inactive and config.have("systemctl"):
        for u in (config.LAN_UNIT, config.COMPANION_UNIT):
            if unit_state(u)[1]:
                still_active.append(u)
        if still_active and not stop_err:
            stop_err = "unit still active after off: %s" % ", ".join(still_active)

    if not still_active:
        remove_units()
        _clear_started(cfg_path)

    mpath = config.module_config_path(cfg_path)
    try:
        s = config.load_settings(cfg_path)
    except config.Invalid as cfg_err:
        if stop_err:
            return {
                "ok": False,
                "stopped": False,
                "activeUnits": still_active,
                "configError": str(cfg_err),
                "message": "%s; invalid config %s was not modified: %s" % (stop_err, mpath, cfg_err),
            }, 1
        return {
            "ok": True,
            "stopped": True,
            "configError": str(cfg_err),
            "message": "off; invalid config %s was not modified: %s" % (mpath, cfg_err),
        }, 0

    s["enabled"] = False
    cfg_write_err = None
    try:
        config.write_atomic(mpath, config.render_module_config(s))
    except OSError as e:
        cfg_write_err = "cannot write %s: %s" % (mpath, e)

    managed, keep, _cur, _lerr = config.check_lan_mouse_managed()
    if managed and cfg_write_err is None:
        try:
            config.write_atomic(config.lan_mouse_config_path(), config.render_lan_mouse_config(s, keep))
        except OSError:
            pass
    signal_companion(signal.SIGHUP)

    if stop_err:
        return {"ok": False, "stopped": False, "activeUnits": still_active, "message": stop_err}, 1
    if cfg_write_err:
        return {"ok": False, "stopped": True, "message": "service stopped, but %s" % cfg_write_err}, 1
    return {"ok": True, "message": "off"}, 0


def do_toggle(cfg_path=None):
    _, active = unit_state(config.LAN_UNIT)
    if active:
        res, code = do_off(cfg_path)
        res["enabled"] = False if res["ok"] else True
        return res, code
    s = config.load_settings(cfg_path)
    res, code = do_off(cfg_path) if s["enabled"] else do_on(cfg_path)
    res["enabled"] = (not s["enabled"]) if res["ok"] else s["enabled"]
    return res, code
