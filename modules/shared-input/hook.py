#!/usr/bin/env -S python3 -I
# SPDX-License-Identifier: GPL-3.0-or-later
"""Module lifecycle hooks (apply, undo, check) for modules/shared-input (docs/MODULES.md)."""

import json
import os
import pathlib
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)

sys.path.insert(1, os.path.dirname(HERE))

import config  # noqa: E402
import hooks  # noqa: E402
import units  # noqa: E402

SETTING_KEYS = (
    "pointer",
    "role",
    "port",
    "capture_backend",
    "clipboard",
    "clipboard_port",
    "clipboard_max_mb",
    "files",
    "file_max_mb",
    "file_receive_dir",
    "announce",
    "guard",
)


def _resolve_paths(payload):
    raw_cfg_dir = payload.get("configDir")
    if isinstance(raw_cfg_dir, str) and raw_cfg_dir.strip():
        config_dir = pathlib.Path(raw_cfg_dir.strip())
    else:
        config_dir = pathlib.Path(config.xdg_config_home()) / "muda"

    # Keep lan-mouse/config.toml isolated alongside configDir when MUDA_USER_DIR is used without XDG_CONFIG_HOME.
    if not os.environ.get("XDG_CONFIG_HOME", "").strip():
        os.environ["XDG_CONFIG_HOME"] = str(config_dir.resolve().parent)

    cfg_path = os.environ.get("MUDA_SHARED_INPUT_CONFIG") or str(config_dir / "shared-input.toml")
    return config_dir, cfg_path


def _switch_wanted_on(config_dir, module_name, s):
    state_file = config_dir / "modules.json"
    if state_file.is_file():
        try:
            state = json.loads(state_file.read_text(encoding="utf-8"))
            if isinstance(state, dict) and isinstance(state.get("enabled"), dict):
                return isinstance(state["enabled"].get(module_name), dict)
        except (OSError, ValueError):
            pass
    return bool(s.get("enabled"))


def do_hook_apply(payload):
    _config_dir, cfg_path = _resolve_paths(payload)
    s_before = config.load_settings(cfg_path)
    s = dict(s_before)
    incoming = payload.get("settings")
    if isinstance(incoming, dict):
        for k in SETTING_KEYS:
            if k in incoming:
                s[k] = incoming[k]
    s = config.validate(s)

    confirmed = [p for p in s.get("peers", []) if p.get("confirmed") is True]
    if not confirmed:
        if s_before.get("enabled"):
            s_off = dict(s, enabled=False)
            config.write_atomic(cfg_path, config.render_module_config(s_off))
        raise config.Invalid("no confirmed peer configured in shared-input.toml")

    if units.foreign_lan_mouse_running():
        raise config.Invalid("refusing to start while unmanaged %s is active" % units.FOREIGN_LAN_UNIT)

    managed, keep, cur, err = config.check_lan_mouse_managed()
    if not managed:
        raise config.Invalid(err)

    config.ensure_private_mode(config.pem_path())

    # Compare before restarting: style/mode reapplies with no change must not interrupt mouse or keyboard.
    s_target = dict(s, enabled=True)
    if (
        s_before == s_target
        and units.units_installed()
        and config.says_the_same(config.render_lan_mouse_config(s_target, keep), cur)
        and units.unit_state(config.LAN_UNIT)[1]
        and units.unit_state(config.COMPANION_UNIT)[1]
    ):
        units._mark_started(cfg_path)
        return

    # Stage merged settings (preserving peers and prior enabled state) before do_on verifies and starts units.
    s_staged = dict(s, enabled=bool(s_before.get("enabled")))
    if s_staged != s_before or not os.path.exists(cfg_path):
        config.write_atomic(cfg_path, config.render_module_config(s_staged))

    res, code = units.do_on(cfg_path=cfg_path, verify_active=True, require_compositor=True)
    if not res.get("ok") or code != 0:
        raise config.Invalid(res.get("message") or "failed to enable shared-input")


def do_hook_undo(payload):
    _config_dir, cfg_path = _resolve_paths(payload)
    res, code = units.do_off(cfg_path=cfg_path, verify_inactive=True, only_if_started=True)
    if not res.get("ok") or code != 0:
        raise config.Invalid(res.get("message") or "failed to stop shared-input units")


def do_hook_check(payload):
    config_dir, cfg_path = _resolve_paths(payload)
    if not config.have("systemctl"):
        raise config.Invalid("systemctl not found")

    s = config.load_settings(cfg_path)
    module_name = str(payload.get("module") or "shared-input")
    want_on = _switch_wanted_on(config_dir, module_name, s)

    _, lan_active = units.unit_state(config.LAN_UNIT)
    _, comp_active = units.unit_state(config.COMPANION_UNIT)

    if want_on:
        if not s.get("enabled"):
            raise config.Invalid("shared-input.toml has enabled = false while module switch is on")
        confirmed = [p for p in s.get("peers", []) if p.get("confirmed") is True]
        if not confirmed:
            raise config.Invalid("no confirmed peer configured in shared-input.toml")
        expected = payload.get("settings")
        if isinstance(expected, dict):
            for k in SETTING_KEYS:
                if k in expected and s.get(k) != expected[k]:
                    raise config.Invalid("shared-input.toml %s=%r does not match module setting %r" % (k, s.get(k), expected[k]))
        managed, keep, cur, err = config.check_lan_mouse_managed()
        if not managed:
            raise config.Invalid(err)
        if not config.says_the_same(config.render_lan_mouse_config(s, keep), cur):
            raise config.Invalid("lan-mouse/config.toml is out of sync with shared-input.toml")
        if not units.units_installed():
            raise config.Invalid("managed systemd units are not installed")
        if not lan_active:
            raise config.Invalid("%s is not active" % config.LAN_UNIT)
        if not comp_active:
            raise config.Invalid("%s is not active" % config.COMPANION_UNIT)
        return

    active_units = [
        u for u, act in ((config.LAN_UNIT, lan_active), (config.COMPANION_UNIT, comp_active)) if act
    ]
    if active_units:
        raise config.Invalid("unit still active while module switch is off: %s" % ", ".join(active_units))
    if s.get("enabled"):
        raise config.Invalid("shared-input.toml has enabled = true while module switch is off")


if __name__ == "__main__":
    try:
        {"apply": do_hook_apply, "undo": do_hook_undo, "check": do_hook_check}[sys.argv[1]](hooks.asked_on_stdin())
    except (OSError, ValueError) as error:
        raise SystemExit(str(error)) from None
