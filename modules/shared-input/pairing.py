# SPDX-License-Identifier: GPL-3.0-or-later
# From: modules/shared-input/shared_input.py, its part of this subject
"""Other computers: found in the network, added with a confirmed fingerprint, moved and removed."""

import ipaddress
import os
import re
import subprocess

import config
import units

HEX_PREFIX_RE = re.compile(r"^[0-9a-f:]{8,}$")


def _unescape_avahi(s):
    out = bytearray()
    i = 0
    while i < len(s):
        ch = s[i]
        if ch == "\\" and i + 1 < len(s):
            m = re.match(r"\\(\d{3})", s[i:])
            if m and int(m.group(1)) < 256:
                out.append(int(m.group(1)))
                i += 4
                continue
            out += s[i + 1].encode("utf-8")
            i += 2
            continue
        out += ch.encode("utf-8")
        i += 1
    return out.decode("utf-8", "replace")


def _parse_txt(raw):
    txt = {}
    for m in re.finditer(r'"((?:[^"\\]|\\.)*)"', raw):
        k, eq, v = _unescape_avahi(m.group(1)).partition("=")
        if eq and k and k.lower() not in txt:
            txt[k.lower()] = v
    return txt


def parse_browse(text, own_fp=None):
    """Parse `avahi-browse -rptk` output into discovered peers with pinned IPs (never hostnames)."""
    by_fp = {}
    for line in text.splitlines():
        if not line.startswith("=;"):
            continue
        fields = line.split(";", 9)
        if len(fields) != 10 or fields[2] not in ("IPv4", "IPv6"):
            continue
        try:
            addr = ipaddress.ip_address(fields[7])
            port = int(fields[8])
        except ValueError:
            continue
        if not 1 <= port <= 65535 or fields[1] == "lo" or addr.is_loopback or addr.is_unspecified or addr.is_multicast:
            continue
        txt = _parse_txt(fields[9])
        fp = (txt.get("fp") or "").strip().lower()
        if not config.FP_RE.match(fp) or fp == own_fp:
            continue
        entry = by_fp.get(fp)
        if entry is None:
            label = config.clean_label(_unescape_avahi(fields[3])) or ("peer-" + fp.replace(":", "")[:8])
            entry = by_fp[fp] = {"label": label, "ips": [], "port": port, "fingerprint": fp, "_ll": []}
        ip_str = str(addr)
        bucket = entry["_ll"] if (addr.version == 6 and addr.is_link_local) else entry["ips"]
        if ip_str not in bucket:
            bucket.append(ip_str)

    out = []
    for entry in by_fp.values():
        ll = entry.pop("_ll")
        entry["ips"].sort(key=lambda x: (ipaddress.ip_address(x).version, x))
        if not entry["ips"] and ll:
            entry["ips"] = ll[:1]
        if entry["ips"]:
            out.append(entry)
    return sorted(out, key=lambda g: (g["label"].lower(), g["fingerprint"]))


def browse_mdns():
    if not config.have("avahi-browse"):
        return "", "avahi-browse not found"
    env = dict(os.environ, LC_ALL="C", LANG="C", LANGUAGE="C")
    try:
        p = subprocess.run(
            ["avahi-browse", "-rptk", config.SERVICE_TYPE],
            capture_output=True,
            text=True,
            timeout=4,
            stdin=subprocess.DEVNULL,
            env=env,
        )
        text, code = p.stdout or "", p.returncode
    except subprocess.TimeoutExpired as e:
        out = e.stdout or ""
        text, code = (out.decode("utf-8", "replace") if isinstance(out, bytes) else out), 0
    except (OSError, subprocess.SubprocessError) as e:
        return "", str(e)
    if code != 0 and "=;" not in text:
        return "", "avahi daemon not running"
    return text, ""


def discover(cfg_path=None):
    text, err = browse_mdns()
    if err:
        return {"available": False, "message": err, "peers": []}
    s = config.load_settings(cfg_path)
    known_fps = {p["fingerprint"] for p in s["peers"]}
    peers = parse_browse(text, config.fingerprint())
    for p in peers:
        p["configured"] = p["fingerprint"] in known_fps
    return {"available": True, "peers": peers}


def peer_list(cfg_path=None):
    s = config.load_settings(cfg_path)
    return {"ok": True, "peers": s["peers"]}, 0


def peer_add(target_ips, fp=None, side="right", label="", port=config.DEFAULT_PORT, clipboard_port=None, cfg_path=None, discovered=None):
    """Add or update a peer using pinned IP literals and a user-confirmed SHA-256 fingerprint."""
    if not target_ips:
        raise config.Invalid("peer add requires at least one pinned IP address")
    if fp is None:
        raise config.Invalid("peer add requires --fp <SHA-256 fingerprint> confirmed on the peer")
    fp_clean = config.clean_fingerprint(fp)
    parsed_ips = config.pinned_ips([x for x in target_ips.split(",") if x.strip()] if isinstance(target_ips, str) else target_ips)
    if not parsed_ips:
        raise config.Invalid("peer add requires at least one pinned IP address")

    # Cross-check against mDNS announcements if provided or available: refuse if an announcement on that IP
    # advertises a different fingerprint (mitigates LAN spoofing / wrong-host pairing).
    disc_peers = discovered
    if disc_peers is None and config.have("avahi-browse"):
        text, err = browse_mdns()
        disc_peers = parse_browse(text, config.fingerprint()) if not err else []
    for d in disc_peers or []:
        if set(parsed_ips) & set(d.get("ips") or []) and d.get("fingerprint") and d["fingerprint"] != fp_clean:
            raise config.Invalid(
                "address %s announces a different fingerprint (%s); refusing to add"
                % (", ".join(parsed_ips), d["fingerprint"])
            )

    s = config.load_settings(cfg_path)
    entry = config.valid_peer(
        {
            "label": config.clean_label(label, 64),
            "position": side,
            "ips": parsed_ips,
            "port": port,
            "clipboard_port": s["clipboard_port"] if clipboard_port is None else clipboard_port,
            "fingerprint": fp_clean,
            "confirmed": True,
        },
        s["clipboard_port"],
    )
    s["peers"] = [p for p in s["peers"] if p["fingerprint"] != fp_clean] + [entry]
    res, code = units.do_set(s, cfg_path=cfg_path)
    res["peer"] = entry
    return res, code


def _matching(peers, target, verb):
    """The computers with this fingerprint (or the start of it), name or address."""
    wanted = str(target or "").strip().lower()
    if not wanted:
        raise config.Invalid("peer %s requires a fingerprint, label, or IP address" % verb)
    try:
        address = str(ipaddress.ip_address(wanted))
    except ValueError:
        address = None
    prefix = HEX_PREFIX_RE.match(wanted)
    return [p for p in peers if (prefix and p["fingerprint"].startswith(wanted)) or wanted == p["label"].lower() or address in p["ips"]]


def _nobody(target):
    return {"ok": False, "message": "no configured peer matching %r" % (target,)}, 1


def peer_move(target, side, cfg_path=None):
    """Move an existing paired peer to a new screen edge (left|right|top|bottom)."""
    if side not in config.POSITIONS:
        raise config.Invalid("position must be left, right, top or bottom")
    s = config.load_settings(cfg_path)
    found = _matching(s["peers"], target, "move")
    if not found:
        return _nobody(target)
    moved = found[0]
    moved["position"] = side
    res, code = units.do_set(s, cfg_path=cfg_path)
    if res["ok"]:
        res["peer"] = moved
    return res, code


def peer_remove(target, cfg_path=None):
    s = config.load_settings(cfg_path)
    gone = _matching(s["peers"], target, "remove")
    if not gone:
        return _nobody(target)
    s["peers"] = [p for p in s["peers"] if p not in gone]
    res, code = units.do_set(s, cfg_path=cfg_path)
    if res["ok"]:
        res["removed"] = len(gone)
    return res, code
