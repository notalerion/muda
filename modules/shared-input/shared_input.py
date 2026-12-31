#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Configuration writer and CLI for the optional muda shared-input module.

Reads $XDG_CONFIG_HOME/muda/shared-input.toml (or MUDA_SHARED_INPUT_CONFIG / --config PATH)
and renders $XDG_CONFIG_HOME/lan-mouse/config.toml atomically.

  shared_input.py status          one JSON line with module config, fingerprint and service state
  shared_input.py is-enabled      exit 0 iff enabled = true in shared-input.toml (systemd ExecCondition)
  shared_input.py apply           validate shared-input.toml, write lan-mouse/config.toml (refusing if
                                  unmanaged), reload companion and restart lan-mouse if active
  shared_input.py set JSON|-      validate JSON, write shared-input.toml and lan-mouse/config.toml, apply
  shared_input.py sync            ExecStartPre helper: update lan-mouse/config.toml when managed by muda
  shared_input.py check-compositor
                                  ExecStartPre helper: exit 0 iff current session compositor socket answers
  shared_input.py on | off | toggle
                                  set enabled true/false in shared-input.toml, sync, and start/stop units
  shared_input.py fingerprint     print this machine's SHA-256 certificate fingerprint (or null, exit 1)
  shared_input.py discover        on-demand mDNS browse (_muda-input._udp) via avahi-browse
  shared_input.py peer list
  shared_input.py peer add IP[,IP...] --fp FP [--side left|right|top|bottom] [--port N] [--label L]
  shared_input.py peer remove TARGET

Security invariants:
  - Module is disabled by default (enabled = false).
  - Outgoing peers require pinned IP literals and confirmed SHA-256 fingerprints; hostnames are refused.
  - A give-only machine authorizes nobody in lan-mouse/config.toml; a receive-only machine adds no [[clients]].
  - No machine names, distro package managers, or network profile edits.
"""

import json
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import compositor  # noqa: E402
import config  # noqa: E402
import pairing  # noqa: E402
import units  # noqa: E402


def status(cfg_path=None):
    s = config.load_settings(cfg_path)
    installed = config.have("lan-mouse") or os.path.exists(units.LAN_MOUSE_BIN)
    unit_enabled, unit_active = units.unit_state(config.LAN_UNIT)
    _, comp_active = units.unit_state(config.COMPANION_UNIT)
    return {
        "installed": installed,
        "enabled": s["enabled"],
        "pointer": s["pointer"],
        "unitEnabled": unit_enabled,
        "active": unit_active,
        "companionActive": comp_active,
        "fingerprint": config.fingerprint(),
        "role": s["role"],
        "effectiveRole": config.effective_role(s["role"]),
        "port": s["port"],
        "captureBackend": s["capture_backend"],
        "clipboard": s["clipboard"],
        "clipboardPort": s["clipboard_port"],
        "clipboardMaxMb": s["clipboard_max_mb"],
        "files": s["files"],
        "fileMaxMb": s["file_max_mb"],
        "fileReceiveDir": s["file_receive_dir"],
        "announce": s["announce"],
        "guard": s["guard"],
        "peers": s["peers"],
        "companion": config.read_json(config.companion_status_path()),
        "guardState": config.read_json(config.guard_state_path()),
    }


def _emit(obj, code=0):
    print(json.dumps(obj, ensure_ascii=False, separators=(",", ":")))
    return code


def _json_arg(args):
    raw = args[0] if args and args[0] != "-" else sys.stdin.read()
    try:
        return json.loads(raw)
    except ValueError:
        raise config.Invalid("input is not valid JSON")


def _parse_peer_cli(args, cfg_path=None):
    sub = args[0] if args else ""
    if sub == "list" and len(args) == 1:
        return pairing.peer_list(cfg_path)
    if sub == "remove" and len(args) == 2:
        return pairing.peer_remove(args[1], cfg_path)
    if sub == "move" and len(args) == 3:
        return pairing.peer_move(args[1], args[2], cfg_path)
    if sub == "add" and len(args) >= 2:
        target = None
        opts = {"cfg_path": cfg_path}
        flags = {"--side": "side", "--fp": "fp", "--label": "label", "--name": "label", "--port": "port"}
        i = 1
        while i < len(args):
            tok = args[i]
            if tok in flags and i + 1 < len(args):
                opts[flags[tok]] = args[i + 1]
                i += 2
                continue
            if tok.startswith("--") or target is not None:
                raise config.Invalid("unknown or duplicate argument: %r" % tok)
            target = tok
            i += 1
        if "port" in opts:
            try:
                opts["port"] = int(opts["port"])
            except ValueError:
                raise config.Invalid("port must be an integer from 1 to 65535")
        return pairing.peer_add(target, **opts)
    raise config.Invalid(
        "usage: peer list | peer add IP[,IP...] --fp FP [--side left|right|top|bottom] [--port N] [--label L] | peer remove TARGET"
    )


def main(argv=None):
    args = list(sys.argv[1:] if argv is None else argv)
    cfg_path = None
    if len(args) >= 2 and args[0] == "--config":
        cfg_path = args[1]
        args = args[2:]

    cmd = args[0] if args else ""
    rest = args[1:]
    try:
        if cmd == "status":
            return _emit(status(cfg_path))
        if cmd == "is-enabled":
            return 0 if config.load_settings(cfg_path)["enabled"] else 1
        if cmd == "apply":
            if rest:
                raise config.Invalid("apply takes no arguments; edit shared-input.toml or use 'set JSON'")
            return _emit(*units.do_apply(cfg_path=cfg_path))
        if cmd == "set":
            if not rest:
                raise config.Invalid("set requires a JSON argument or '-' for stdin")
            return _emit(*units.do_set(_json_arg(rest), cfg_path=cfg_path))
        if cmd == "sync":
            return _emit(*units.do_sync(cfg_path))
        if cmd == "check-compositor":
            return _emit(*compositor.do_check_compositor())
        if cmd == "on":
            if any(a not in ("--verify-active", "--no-compositor-check") for a in rest):
                raise config.Invalid("usage: on [--verify-active]")
            return _emit(
                *units.do_on(
                    cfg_path,
                    verify_active=("--verify-active" in rest),
                    require_compositor=("--no-compositor-check" not in rest),
                )
            )
        if cmd == "off":
            if any(a != "--verify-stopped" for a in rest):
                raise config.Invalid("usage: off [--verify-stopped]")
            return _emit(*units.do_off(cfg_path, verify_inactive=("--verify-stopped" in rest)))
        if cmd == "toggle":
            return _emit(*units.do_toggle(cfg_path))
        if cmd == "fingerprint":
            fp = config.fingerprint()
            print(fp if fp else "null")
            return 0 if fp else 1
        if cmd == "discover":
            return _emit(pairing.discover(cfg_path))
        if cmd == "peer":
            return _emit(*_parse_peer_cli(rest, cfg_path=cfg_path))
    except config.Invalid as e:
        return _emit({"ok": False, "message": str(e)}, 2)

    sys.stderr.write((__doc__ or "").strip().splitlines()[0] + "\n")
    return 2


if __name__ == "__main__":
    sys.exit(main())
