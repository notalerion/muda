#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Module lifecycle hooks (apply, undo, check) for modules/shared-input (docs/MODULES.md)."""

import json
import os
import pathlib
import sys
import tomllib

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)

import shared_input  # noqa: E402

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


def _fail(msg):
    print(str(msg), file=sys.stderr)
    return 1


def _read_payload():
    raw = sys.stdin.read() or "{}"
    try:
        data = json.loads(raw)
    except ValueError as exc:
        raise shared_input.Invalid("invalid hook payload JSON: %s" % exc)
    if not isinstance(data, dict):
        raise shared_input.Invalid("hook payload must be a JSON object")
    return data


def _resolve_paths(payload):
    raw_cfg_dir = payload.get("configDir")
    if isinstance(raw_cfg_dir, str) and raw_cfg_dir.strip():
        config_dir = pathlib.Path(raw_cfg_dir.strip())
    else:
        config_dir = pathlib.Path(shared_input.xdg_config_home()) / "muda"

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
    s_before = shared_input.load_settings(cfg_path)
    s = dict(s_before)
    incoming = payload.get("settings")
    if isinstance(incoming, dict):
        for k in SETTING_KEYS:
            if k in incoming:
                s[k] = incoming[k]
    s = shared_input.validate(s)

    confirmed = [p for p in s.get("peers", []) if p.get("confirmed") is True]
    if not confirmed:
        if s_before.get("enabled"):
            s_off = dict(s, enabled=False)
            shared_input.write_atomic(cfg_path, shared_input.render_module_config(s_off))
        return _fail("no confirmed peer configured in shared-input.toml")

    if shared_input.foreign_lan_mouse_running():
        return _fail("refusing to start while unmanaged %s is active" % shared_input.FOREIGN_LAN_UNIT)

    managed, keep, cur, err = shared_input.check_lan_mouse_managed()
    if not managed:
        return _fail(err)

    shared_input.ensure_private_mode(shared_input.pem_path())

    # Compare before restarting: style/mode reapplies with no change must not interrupt mouse or keyboard.
    s_target = dict(s, enabled=True)
    if (
        s_before == s_target
        and shared_input.units_installed()
        and cur is not None
        and shared_input.owned_view(tomllib.loads(shared_input.render_lan_mouse_config(s_target, keep)))
        == shared_input.owned_view(cur)
        and shared_input.unit_state(shared_input.LAN_UNIT)[1]
        and shared_input.unit_state(shared_input.COMPANION_UNIT)[1]
    ):
        shared_input._mark_started(cfg_path)
        return 0

    # Stage merged settings (preserving peers and prior enabled state) before do_on verifies and starts units.
    s_staged = dict(s, enabled=bool(s_before.get("enabled")))
    if s_staged != s_before or not os.path.exists(cfg_path):
        shared_input.write_atomic(cfg_path, shared_input.render_module_config(s_staged))

    res, code = shared_input.do_on(cfg_path=cfg_path, verify_active=True, require_compositor=True)
    if not res.get("ok") or code != 0:
        return _fail(res.get("message") or "failed to enable shared-input")
    return 0


def do_hook_undo(payload):
    _config_dir, cfg_path = _resolve_paths(payload)
    res, code = shared_input.do_off(cfg_path=cfg_path, verify_inactive=True, only_if_started=True)
    if not res.get("ok") or code != 0:
        return _fail(res.get("message") or "failed to stop shared-input units")
    return 0


def do_hook_check(payload):
    config_dir, cfg_path = _resolve_paths(payload)
    if not shared_input.have("systemctl"):
        return _fail("systemctl not found")

    s = shared_input.load_settings(cfg_path)
    module_name = str(payload.get("module") or "shared-input")
    want_on = _switch_wanted_on(config_dir, module_name, s)

    _, lan_active = shared_input.unit_state(shared_input.LAN_UNIT)
    _, comp_active = shared_input.unit_state(shared_input.COMPANION_UNIT)

    if want_on:
        if not s.get("enabled"):
            return _fail("shared-input.toml has enabled = false while module switch is on")
        confirmed = [p for p in s.get("peers", []) if p.get("confirmed") is True]
        if not confirmed:
            return _fail("no confirmed peer configured in shared-input.toml")
        expected = payload.get("settings")
        if isinstance(expected, dict):
            for k in SETTING_KEYS:
                if k in expected and s.get(k) != expected[k]:
                    return _fail("shared-input.toml %s=%r does not match module setting %r" % (k, s.get(k), expected[k]))
        managed, keep, cur, err = shared_input.check_lan_mouse_managed()
        if not managed:
            return _fail(err)
        want_lm = tomllib.loads(shared_input.render_lan_mouse_config(s, keep))
        if cur is None or shared_input.owned_view(want_lm) != shared_input.owned_view(cur):
            return _fail("lan-mouse/config.toml is out of sync with shared-input.toml")
        if not shared_input.units_installed():
            return _fail("managed systemd units are not installed")
        if not lan_active:
            return _fail("%s is not active" % shared_input.LAN_UNIT)
        if not comp_active:
            return _fail("%s is not active" % shared_input.COMPANION_UNIT)
        return 0

    active_units = [
        u for u, act in ((shared_input.LAN_UNIT, lan_active), (shared_input.COMPANION_UNIT, comp_active)) if act
    ]
    if active_units:
        return _fail("unit still active while module switch is off: %s" % ", ".join(active_units))
    if s.get("enabled"):
        return _fail("shared-input.toml has enabled = true while module switch is off")
    return 0


def main(argv=None):
    args = list(sys.argv[1:] if argv is None else argv)
    action = args[0] if args else ""
    try:
        payload = _read_payload()
        if action == "apply":
            return do_hook_apply(payload)
        if action == "undo":
            return do_hook_undo(payload)
        if action == "check":
            return do_hook_check(payload)
    except shared_input.Invalid as exc:
        return _fail(exc)
    except OSError as exc:
        return _fail(exc)
    return _fail("usage: hook.py apply|undo|check")


if __name__ == "__main__":
    raise SystemExit(main())
