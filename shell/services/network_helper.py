#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""What nmcli cannot do for services/NetworkSignIn.qml: sign in to school and company networks (802.1X),
say why a try failed, repair one network for old equipment, the sign-in page of a hotel.

  network_helper.py < REQUEST     one JSON object: { "do": NAME, ... }, see the functions do_*

Answers with lines of JSON on the output: { "step": ... } while it works, then { "done": true, ... }.
Passwords come in with the request and go to NetworkManager over D-Bus. Never in an argument, a
message, a log or a file. Kinds of failure are words; the texts are in NetworkSignIn.qml.
"""
import base64
import json
import os
import pwd
import re
import shutil
import signal
import socket
import struct
import subprocess
import sys
import time
import uuid
import warnings
import xml.etree.ElementTree as ET

# Not at the top: without them the shell gets an answer it can explain
NM = GLib = GObject = None

TLS_OLD = 0x20 | 0x40  # NMSetting8021xAuthFlags: tls-1-0-enable, tls-1-1-enable
OLD_CIPHERS = "DEFAULT@SECLEVEL=0"  # short keys of old servers
PMF_DISABLE, PMF_OPTIONAL = 1, 2
POWERSAVE_DISABLE = 2
MAC_OF_NM = {"fixed": "permanent", "random": "random", "stable": "stable"}
BAND_OF_NM = {"2.4": "bg", "5": "a", "6": "6GHz"}
WAIT, SLOW = 45, 90  # seconds: for a connection, for an address from a slow server


def say(**answer):
    print(json.dumps(answer), flush=True)


def load():
    global NM, GLib, GObject
    warnings.simplefilter("ignore")  # old names that still work; the new ones are missing in older systems
    import gi
    gi.require_version("NM", "1.0")
    from gi.repository import NM as nm, GLib as glib, GObject as gobject
    NM, GLib, GObject = nm, glib, gobject


def wait_for(thing, name, *args):
    """Runs one asynchronous call of libnm, NAME_async and NAME_finish, to its end."""
    loop, box = GLib.MainLoop(), []

    def ready(source, result, *_):
        try:
            box.append((getattr(thing, f"{name}_finish")(result), None))
        except GLib.Error as e:
            box.append((None, e))
        loop.quit()

    getattr(thing, f"{name}_async")(*args, None, ready)
    loop.run()
    value, error = box[0]
    if error:
        raise error
    return value


def told(command):
    """What a program of the system says, empty when it is missing or does not answer."""
    try:
        return subprocess.run(command, capture_output=True, text=True, errors="replace", timeout=5).stdout
    except (OSError, subprocess.TimeoutExpired):
        return ""


def start_alone(command):
    subprocess.Popen(command, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)


# ---- Why it failed ---------------------------------------------------------------------------

def journal(since):
    """The lines of NetworkManager and wpa_supplicant; empty for a user who may not read them."""
    return told(["journalctl", "-q", "-o", "cat", "--no-pager", "--since", f"@{int(since)}", "-u", "NetworkManager", "-u", "wpa_supplicant", "-u", "iwd"])


OLD_TLS = re.compile(r"unsupported protocol|protocol version|version too low|no protocols available|dh key too small|ee key too small|ca md too weak"
                     r"|unsafe legacy renegotiation|no shared cipher|insufficient security|handshake failure|wrong signature type|legacy sigalg", re.I)


def explain(reason, lines, enterprise=False):
    """reason: NMDeviceStateReason, 0 for unknown. The journal knows more, so it goes first."""
    cert = re.search(r"CTRL-EVENT-EAP-TLS-CERT-ERROR reason=(\d+) depth=(\d+) subject='(.*?)' err='(.*?)'", lines)
    if cert:
        err = cert[4]
        what = "name" if re.search(r"mismatch", err, re.I) else "date" if re.search(r"expired|not yet valid", err, re.I) else "unknown"
        # depth 0 is the server itself; the name is all a user can compare with what the school says
        server = re.findall(r"CTRL-EVENT-EAP-PEER-CERT depth=0 subject='(.*?)'(?:.*?hash=([0-9a-f]+))?", lines)
        subject, digest = server[-1] if server else (cert[3], "")
        name = re.search(r"CN=([^/,]+)", subject)
        issuer = re.findall(r"CTRL-EVENT-EAP-PEER-CERT depth=[1-9] subject='(.*?)'", lines)
        signer = re.search(r"CN=([^/,]+)", issuer[0]) if issuer else None
        return {"kind": "certificate", "certificate": {
            "problem": what, "server": name[1].strip() if name else subject, "issuer": signer[1].strip() if signer else "", "sha256": digest}}
    if OLD_TLS.search(lines):
        return {"kind": "old"}
    if re.search(r"pre-shared key may be incorrect|reason=WRONG_KEY", lines):
        return {"kind": "password"}
    if re.search(r"CTRL-EVENT-EAP-FAILURE|EAP-MSCHAPV2: .*(failure|error 691)|reason=AUTH_FAILED", lines):
        return {"kind": "user" if enterprise else "password"}
    refused = re.search(r"CTRL-EVENT-(?:ASSOC|AUTH)-REJECT .*?status_code=(\d+)", lines)
    if refused:
        # IEEE 802.11 status codes: 17 no room for another device, 30/31 protected management frames
        return {"kind": {"17": "full", "30": "old", "31": "old"}.get(refused[1], "refused")}
    if reason in (5, 6, 15, 16, 17) or re.search(r"dhcp4 .*(timed out|state changed .* -> timeout)", lines):
        return {"kind": "address"}
    if reason == 7:
        return {"kind": "user" if enterprise else "password"}
    return {"kind": {53: "range", 11: "timeout", 40: "cable", 35: "device", 36: "device", 1000: "timeout"}.get(reason, "other")}


def no_country():
    """Without a country Linux leaves out channels that other devices use (12, 13, much of 5 and 6 GHz)."""
    rules = told(["iw", "reg", "get"])
    return bool(re.search(r"^country 00", rules, re.M)) and not re.search(r"^country [A-Z]{2}", rules, re.M)


def do_explain(req):
    """After a try with nmcli: { since, reason, enterprise }"""
    answer = explain(int(req.get("reason") or 0), journal(req["since"]), bool(req.get("enterprise")))
    if answer["kind"] == "range" and no_country():
        answer["kind"] = "country"
    return answer


# ---- eduroam: .eap-config files (CAT) ----------------------------------------------------------

def read_cat(path):
    with open(path, "rb") as f:
        raw = f.read(1 << 20)
    if b"<!DOCTYPE" in raw or b"<!ENTITY" in raw:
        raise ValueError("not an eap-config file")
    root = ET.fromstring(raw)
    for e in root.iter():
        e.tag = e.tag.rsplit("}", 1)[-1]
    provider = root if root.tag == "EAPIdentityProvider" else root.find("EAPIdentityProvider")
    if provider is None:
        raise ValueError("not an eap-config file")

    def text(node, where):
        found = node.find(where) if node is not None else None
        return (found.text or "").strip() if found is not None else ""

    for m in provider.iterfind("AuthenticationMethods/AuthenticationMethod"):
        outer = {"13": "tls", "21": "ttls", "25": "peap"}.get(text(m, "EAPMethod/Type"))
        inner = {"26": "mschapv2", "6": "gtc"}.get(text(m, "InnerAuthenticationMethod/EAPMethod/Type")) \
            or {"1": "pap", "2": "chap", "3": "mschap", "4": "mschapv2"}.get(text(m, "InnerAuthenticationMethod/NonEAPAuthMethod/Type"))
        if not outer or outer != "tls" and not inner:
            continue
        server, client = m.find("ServerSideCredential"), m.find("ClientSideCredential")
        cas = [base64.b64decode(ca.text or "") for ca in (server.iterfind("CA") if server is not None else [])]
        pem = "".join(ca.decode() if ca.startswith(b"-----") else
                      "-----BEGIN CERTIFICATE-----\n" + base64.encodebytes(ca).decode() + "-----END CERTIFICATE-----\n" for ca in cas)
        names = [n.text.strip() for n in (server.iterfind("ServerID") if server is not None else []) if n.text]
        return {
            "name": text(provider, "ProviderInfo/DisplayName"), "help": text(provider, "ProviderInfo/Helpdesk/EmailAddress") or text(provider, "ProviderInfo/Helpdesk/WebAddress"),
            "ssids": [s.text for s in provider.iterfind("CredentialApplicability/IEEE80211/SSID") if s.text],
            "wired": provider.find("CredentialApplicability/IEEE8023") is not None,
            "method": outer, "inner": inner or "", "ca": pem, "domains": names,
            "anonymous": text(client, "OuterIdentity"), "suffix": text(client, "InnerIdentitySuffix"), "user": text(client, "UserName"),
            "password": text(client, "Password"), "key": text(client, "ClientCertificate"), "keyPassword": text(client, "Passphrase")}
    raise ValueError("no known method")


def do_cat(req):
    """{ path } of an .eap-config file; the answer says what is in it, never the secrets."""
    try:
        cat = read_cat(req["path"])
    except (OSError, ValueError, ET.ParseError):
        return {"kind": "file"}
    return {"kind": "", "cat": {
        **{k: cat[k] for k in ("name", "help", "ssids", "wired", "method", "domains", "suffix", "user")},
        "needsPassword": cat["method"] != "tls" and not cat["password"], "needsKeyPassword": cat["method"] == "tls" and bool(cat["key"]) and not cat["keyPassword"],
        "checked": bool(cat["ca"] and cat["domains"])}}


# ---- Profiles ----------------------------------------------------------------------------------

def connection(kind, name, *settings, **own):
    """Does not start by itself until it worked once: a wrong password again and again locks an account."""
    con = NM.SimpleConnection.new()
    for s in (NM.SettingConnection(id=name, uuid=str(uuid.uuid4()), type=kind, **{"autoconnect": False, **own}), *settings):
        con.add_setting(s)
    return con


def wifi(ssid, hidden):
    return NM.SettingWireless(ssid=GLib.Bytes.new(ssid), hidden=bool(hidden))


def offers(ap, flag):
    return bool(ap and ap.get_rsn_flags() & getattr(getattr(NM, "80211ApSecurityFlags"), flag))


def sign_in_settings(req):
    """The 802-1x part. trust: "" the authorities this system knows, "file" req.ca, "none" only after the
    user was told what it means."""
    s = NM.Setting8021x.new()
    cat = read_cat(req["cat"]) if req.get("cat") else {}
    method, inner = cat.get("method") or req.get("method") or "", cat.get("inner") or req.get("inner") or "mschapv2"
    user = req.get("user") or cat.get("user") or ""
    if cat.get("suffix") and "@" not in user:
        user += "@" + cat["suffix"].lstrip("@")
    # Without a choice the server takes the one of the two it knows
    for m in [method] if method else ["peap", "ttls"]:
        s.add_eap_method(m)
    s.props.identity = user
    anonymous = req.get("anonymous") or cat.get("anonymous")
    if anonymous:
        s.props.anonymous_identity = anonymous
    if method == "tls":
        key = req.get("key") or ""
        word = req.get("keyPassword") or cat.get("keyPassword") or ""
        if cat.get("key"):
            blob = base64.b64decode(cat["key"])
            data = GLib.Bytes.new(blob)
            s.props.private_key = s.props.client_cert = data
            s.props.private_key_password = word
        else:
            # As data and not as a path: NetworkManager keeps it, the download can go
            scheme = NM.Setting8021xCKScheme.BLOB
            unknown = NM.Setting8021xCKFormat.UNKNOWN
            s.set_private_key(key, word, scheme, unknown)
            if s.get_private_key_format() != NM.Setting8021xCKFormat.PKCS12:
                s.set_client_cert(req.get("clientCert") or key, scheme, unknown)
    else:
        s.props.phase2_auth = inner
        s.props.password = req.get("password") or cat.get("password") or ""
    trust = req.get("trust") or ""
    # Any website has a certificate of a known authority: the name is what makes it the school's
    domains = cat.get("domains") or [d for d in re.split(r"[;, ]+", req.get("domain") or "") if d]
    if not domains and "@" in user:
        domains = [d for d in [user.rsplit("@", 1)[1]] if d]
    if cat.get("ca"):
        s.props.ca_cert = GLib.Bytes.new(cat["ca"].encode())
    elif trust == "file":
        s.set_ca_cert(req["ca"], NM.Setting8021xCKScheme.BLOB, NM.Setting8021xCKFormat.UNKNOWN)
    elif trust != "none":
        s.props.system_ca_certs = True
    if domains and trust != "none":
        s.props.domain_suffix_match = ";".join(domains)
    return s


def sign_in_profile(req, ap):
    sign_in = sign_in_settings(req)
    if req.get("card"):
        return connection("802-3-ethernet", req.get("name") or req["card"], NM.SettingWired(), sign_in, interface_name=req["card"], autoconnect_priority=1)
    only_suite_b = offers(ap, "KEY_MGMT_EAP_SUITE_B_192") and not offers(ap, "KEY_MGMT_802_1X")
    return connection("802-11-wireless", req["ssid"], wifi(req["ssid"].encode(), req.get("hidden")),
                      NM.SettingWirelessSecurity(key_mgmt="wpa-eap-suite-b-192" if only_suite_b else "wpa-eap"), sign_in)


def heard(client, ssid):
    """The access points in reach that have this name."""
    return [ap for d in client.get_devices() if isinstance(d, NM.DeviceWifi) for ap in d.get_access_points()
            if ssid and ap.get_ssid() and ap.get_ssid().get_data() == ssid]


def access_point(client, ssid):
    return max(heard(client, ssid), key=lambda ap: ap.get_strength(), default=None)


def ssid_of(con):
    w = con.get_setting_wireless()
    return w.get_ssid().get_data() if w and w.get_ssid() else None


STOPPED = 1001
stop = {"now": False, "tell": None, "shell": 0}


def stop_on_signal():
    """The user closed the window: the try ends and leaves nothing behind."""
    def asked():
        stop["now"] = True
        if stop["tell"]:
            stop["tell"]()
        return True

    for s in (signal.SIGTERM, signal.SIGINT, signal.SIGHUP):
        GLib.unix_signal_add(GLib.PRIORITY_HIGH, s, asked)


def activate(client, con, device=None):
    """Starts a saved profile and waits for the end. Returns the reason: -1 it works, 1000 no end, STOPPED."""
    if stop["now"]:
        return STOPPED
    loop, end = GLib.MainLoop(), []

    def finish(reason):
        if not end:
            end.append(reason)
            loop.quit()

    ac = wait_for(client, "activate_connection", con, device, None)
    watched = []

    def state(*_):
        now = ac.get_state()
        if now == NM.ActiveConnectionState.ACTIVATED:
            finish(-1)
        elif now == NM.ActiveConnectionState.DEACTIVATED:
            # The device says why, a moment earlier or later
            GLib.timeout_add(300, lambda: finish(0))

    def moved(_device, new, _old, reason):
        if new == NM.DeviceState.FAILED or new == NM.DeviceState.NEED_AUTH and reason == NM.DeviceStateReason.NO_SECRETS:
            finish(int(reason))

    for d in ac.get_devices():
        watched.append((d, d.connect("state-changed", moved)))
    watched.append((ac, ac.connect("notify::state", state)))
    timer = GLib.timeout_add_seconds(WAIT + (SLOW if parts(con)["dhcp"] else 0), lambda: finish(1000))
    stop["tell"] = lambda: finish(STOPPED)
    state()
    if stop["now"]:
        finish(STOPPED)
    if not end:
        loop.run()
    stop["tell"] = None
    if end[0] != 1000:
        GLib.source_remove(timer)
    if end[0] in (1000, STOPPED):
        try:
            wait_for(client, "deactivate_connection", ac)
        except GLib.Error:
            pass
    for obj, handler in watched:
        GObject.Object.disconnect(obj, handler)  # NM.Device has another disconnect
    return end[0]


def delete(con):
    try:
        wait_for(con, "delete")
    except GLib.Error:
        pass


def save(con, on_disk=True):
    wait_for(con, "commit_changes", on_disk)


def add(client, con):
    return wait_for(client, "add_connection", con, True)


def psk(con):
    """The password of a saved Wi-Fi, "" when NetworkManager does not give it."""
    try:
        secrets = wait_for(con, "get_secrets", "802-11-wireless-security")
    except GLib.Error:
        return ""
    return secrets.unpack().get("802-11-wireless-security", {}).get("psk", "")


def on_profile(work):
    """For work on one saved profile, { uuid }."""
    def run(req):
        client = NM.Client.new(None)
        con = client.get_connection_by_uuid(req["uuid"])
        return work(client, con, req) if con else {"kind": "gone"}
    return run


def start_by_itself(con, req):
    con.get_setting_connection().props.autoconnect = bool(req.get("autoconnect", True))
    save(con)


def attempt(client, con, device=None):
    since = time.time() - 1
    try:
        reason = activate(client, con, device)
    except GLib.Error:
        return {"kind": "device"}
    if reason == -1:
        return {"kind": ""}
    if reason == STOPPED:
        return {"kind": "stopped"}
    # The journal is a moment behind
    time.sleep(0.4)
    return explain(reason, journal(since), con.get_setting_802_1x() is not None)


def clear_no(lines):
    """The server said "wrong password", or we can't read what it said."""
    return not lines.strip() or "error 691" in lines


def do_signin(req):
    """{ ssid or card, user, password, method, inner, anonymous, domain, trust, ca, key, clientCert, keyPassword, cat,
    hidden, compatibility }. Older profiles of the same network go only when the new one works."""
    client = NM.Client.new(None)
    ssid = req.get("ssid", "").encode()
    ap = access_point(client, ssid)
    device = client.get_device_by_iface(req["card"]) if req.get("card") else None
    try:
        made = sign_in_profile(req, ap)
        made.verify()
    except (GLib.Error, OSError, ValueError):
        return {"kind": "file" if req.get("cat") or req.get("trust") == "file" or req.get("method") == "tls" else "values"}
    if req.get("trust") != "none" and not made.get_setting_802_1x().props.domain_suffix_match:
        return {"kind": "certificate", "certificate": {"problem": "domain", "server": "", "issuer": "", "sha256": ""}}
    if req.get("compatibility"):
        set_old(made, True, ap)
    con = add(client, made)
    if ssid and not ap and not req.get("hidden"):
        # Not near: nothing was tried, so it waits for the first click of the user
        return {"kind": "", "saved": True}
    answer = attempt(client, con, device)
    # A server that knows neither of the usual two wants the word itself, inside the checked tunnel.
    # Not after a clear "wrong password": schools lock an account after a few
    if answer["kind"] == "user" and not req.get("method") and not req.get("cat") and req.get("trust") != "none" and not clear_no(journal(time.time() - WAIT)):
        s = con.get_setting_802_1x()
        s.clear_eap_methods()
        s.add_eap_method("ttls")
        s.props.phase2_auth = "pap"
        s.props.password = req.get("password") or ""
        say(step="pap")
        save(con)
        second = attempt(client, con, device)
        if second["kind"] == "":
            answer = second
    if answer["kind"] == "" and not req.get("card"):
        for old in client.get_connections():
            if ssid_of(old) == ssid and old.get_uuid() != con.get_uuid():
                delete(old)
    elif answer["kind"] in ("user", "password", "certificate", "stopped"):
        delete(con)
    # What failed in another way stays, for do_rescue with the password it already has
    if answer["kind"] == "":
        start_by_itself(con, req)
    return {**answer, "uuid": con.get_uuid()}


# ---- One network: old equipment, address of the card, proxy ------------------------------------

def mixed(ap):
    """The access point offers WPA2 and WPA3 at once."""
    return offers(ap, "KEY_MGMT_PSK") and offers(ap, "KEY_MGMT_SAE")


def setter(part, name, value):
    """A change of one value: of the part of a profile, where it has this part."""
    def put(con, wanted):
        s = getattr(con, f"get_setting_{part}")()
        if s:
            setattr(s.props, name, value(wanted))
    return put


def set_tls(con, on):
    s = con.get_setting_802_1x()
    if s:
        s.props.phase1_auth_flags = int(s.props.phase1_auth_flags) & ~0x1FF | (TLS_OLD if on else 0)
        if hasattr(s.props, "openssl_ciphers"):
            s.props.openssl_ciphers = OLD_CIPHERS if on else None


def set_mac(con, how):
    s = con.get_setting_wireless() or con.get_setting_wired()
    if s:
        s.props.cloned_mac_address = MAC_OF_NM.get(how)


def set_wpa2(con, on):
    """WPA3 needs protected management frames: without them NetworkManager offers WPA2 only."""
    s = con.get_setting_wireless_security()
    if s and s.props.key_mgmt in ("wpa-psk", "sae"):
        s.props.key_mgmt = "wpa-psk"
        s.props.pmf = PMF_DISABLE if on else 0


def set_dhcp(con, on):
    """Slow or strict servers: more time, the plain address of the card as name. A cable without any
    server gets an address of its own (169.254), enough to reach what is at the other end."""
    s = con.get_setting_ip4_config()
    if s and s.props.method == "auto":
        s.props.dhcp_timeout = SLOW if on else 0
        s.props.dhcp_client_id = "mac" if on else None
        if hasattr(s.props, "link_local") and con.get_setting_wired():
            s.props.link_local = 4 if on else 0  # NMSettingIP4LinkLocal: fallback


def set_first(con, on):
    """Of two networks at once this one carries the traffic; of two Wi-Fi networks it is joined first."""
    for s in (con.get_setting_ip4_config(), con.get_setting_ip6_config()):
        if s:
            s.props.route_metric = 50 if on else -1  # NetworkManager: cable 100, Wi-Fi 600
    con.get_setting_connection().props.autoconnect_priority = 50 if on else 0


def set_proxy(con, url):
    """url: of a file with the rules, "" when the network tells it, None for no proxy."""
    s = con.get_setting_proxy() or NM.SettingProxy.new()
    s.props.method = NM.SettingProxyMethod.NONE if url is None else NM.SettingProxyMethod.AUTO
    s.props.pac_url = url or None
    con.add_setting(s)


set_frames = setter("wireless_security", "pmf", lambda on: PMF_OPTIONAL if on else 0)
set_power = setter("wireless", "powersave", lambda on: POWERSAVE_DISABLE if on else 0)
set_band = setter("wireless", "band", BAND_OF_NM.get)
set_ipv6 = setter("ip6_config", "method", lambda on: "auto" if on else "disabled")
set_hidden = setter("wireless", "hidden", bool)
CHANGES = {"tls": set_tls, "mac": set_mac, "frames": set_frames, "wpa2": set_wpa2, "power": set_power, "dhcp": set_dhcp,
           "band": set_band, "ipv6": set_ipv6, "first": set_first, "hidden": set_hidden}


def set_old(con, on, ap):
    set_tls(con, on)
    set_mac(con, "fixed" if on else "")
    set_frames(con, on)
    if on and mixed(ap):
        set_wpa2(con, True)
    set_power(con, on)
    set_dhcp(con, on)
    if not on:
        set_band(con, "")
        ip6 = con.get_setting_ip6_config()
        if ip6 and ip6.props.method == "disabled":
            set_ipv6(con, True)


def ours(table, theirs, other=""):
    return next((name for name, value in table.items() if value == theirs), other if theirs else "")


def parts(con):
    x, sec, w = con.get_setting_802_1x(), con.get_setting_wireless_security(), con.get_setting_wireless()
    card, ip4, ip6 = w or con.get_setting_wired(), con.get_setting_ip4_config(), con.get_setting_ip6_config()
    return {"tls": bool(x and int(x.props.phase1_auth_flags) & TLS_OLD), "mac": ours(MAC_OF_NM, card.props.cloned_mac_address, "other") if card else "",
            "frames": bool(sec and sec.props.pmf == PMF_OPTIONAL), "wpa2": bool(sec and sec.props.pmf == PMF_DISABLE), "power": bool(w and w.props.powersave == POWERSAVE_DISABLE),
            "dhcp": bool(ip4 and ip4.props.dhcp_timeout >= SLOW), "band": ours(BAND_OF_NM, w.props.band) if w else "",
            "ipv6": not ip6 or ip6.props.method != "disabled", "first": bool(ip4 and ip4.props.route_metric == 50)}


def compatibility(con):
    p, x, sec, w = parts(con), con.get_setting_802_1x(), con.get_setting_wireless_security(), con.get_setting_wireless()
    if not any(p[k] for k in ("tls", "mac", "frames", "wpa2", "power", "dhcp", "band")) and p["ipv6"]:
        return "automatic"
    # A fixed address needs nothing of DHCP
    plain = not con.get_setting_ip4_config() or con.get_setting_ip4_config().props.method != "auto"
    if p["mac"] == "fixed" and (p["tls"] or not x) and (p["frames"] or p["wpa2"] or not sec) and (p["power"] or not w) and (p["dhcp"] or plain) and not p["band"] and p["ipv6"]:
        return "old"
    return "custom"


@on_profile
def do_read(_client, con, _req):
    """What the page of a network shows."""
    x, w, sec, proxy = con.get_setting_802_1x(), con.get_setting_wireless(), con.get_setting_wireless_security(), con.get_setting_proxy()
    auto = proxy and proxy.props.method == NM.SettingProxyMethod.AUTO
    keys = sec.props.key_mgmt if sec else ""
    return {"kind": "", "profile": {
        "compatibility": compatibility(con), **parts(con), "wifi": bool(w), "hidden": bool(w and w.props.hidden),
        "signIn": bool(x), "user": (x.props.identity or "") if x else "", "method": ", ".join(x.get_eap_method(i) for i in range(x.get_num_eap_methods())) if x else "",
        "unchecked": bool(x and not x.props.system_ca_certs and not x.props.ca_cert and not x.props.ca_path),
        "domain": (x.props.domain_suffix_match or "") if x else "",
        "personal": keys in ("wpa-psk", "sae"), "shares": bool(w) and keys in ("", "wpa-psk", "sae"),
        "proxy": "auto" if auto else "none", "proxyUrl": (proxy.props.pac_url or "") if auto else ""}}


@on_profile
def do_change(client, con, req):
    """{ uuid, set: { compatibility | one of CHANGES | proxy + proxyUrl } }. Used from the next connection on."""
    wanted = req["set"]
    for key, value in wanted.items():
        if key in CHANGES:
            CHANGES[key](con, value)
        elif key == "compatibility" and value in ("automatic", "old"):
            set_old(con, value == "old", access_point(client, ssid_of(con)))
        elif key == "proxy":
            set_proxy(con, (wanted.get("proxyUrl") or "") if value == "auto" else None)
    try:
        save(con)
    except GLib.Error:
        return {"kind": "values"}
    return do_read(req)


def keep_word(con, word, on_disk):
    con.get_setting_wireless_security().props.psk = word
    save(con, on_disk)


@on_profile
def do_password(client, con, req):
    """{ uuid, password }: another password in the same profile. On the disk only when it works, else the old one is back."""
    sec = con.get_setting_wireless_security()
    if not sec or sec.props.key_mgmt not in ("wpa-psk", "sae"):
        return {"kind": "enterprise"}
    old = psk(con)
    try:
        keep_word(con, req["password"], False)
    except GLib.Error:
        return {"kind": "values"}
    answer = attempt(client, con)
    if answer["kind"] == "":
        keep_word(con, req["password"], True)
    elif old:
        keep_word(con, old, True)
    return answer


@on_profile
def do_rescue(client, con, req):
    """{ uuid, kind }: the steps of old equipment one by one, then all together; the first that works stays.
    kind: why it failed, to begin with what fits. The check of the certificate is never one of the steps."""
    x, sec, near = con.get_setting_802_1x(), con.get_setting_wireless_security(), heard(client, ssid_of(con))
    ap, bands = access_point(client, ssid_of(con)), {a.get_frequency() // 1000 for a in near}
    before = NM.SimpleConnection.new_clone(con)
    # The slow band reaches further, and old cards and routers agree on it
    steps = [(name, value) for name, value, fits in (
        ("mac", "fixed", True), ("frames", True, sec), ("wpa2", True, mixed(ap)), ("tls", True, x),
        ("band", "2.4", 2 in bands and len(bands) > 1), ("dhcp", True, True)) if fits]
    first = {"address": "dhcp", "old": "tls" if x else "frames", "timeout": "band"}.get(req.get("kind"))
    steps.sort(key=lambda step: step[0] != first)
    steps.append(("all", True))
    answer = {"kind": "other"}
    for name, value in steps:
        say(step=name)
        con.replace_settings_from_connection(before)
        if name == "all":
            set_old(con, True, ap)
        else:
            CHANGES[name](con, value)
        save(con)
        answer = attempt(client, con)
        if answer["kind"] == "":
            start_by_itself(con, req)
            return {"kind": "", "worked": name, "uuid": con.get_uuid()}
        # More tries change nothing about these, and could lock an account
        if answer["kind"] in ("certificate", "range", "device", "stopped") or answer["kind"] in ("user", "password") and name != steps[-1][0]:
            break
    con.replace_settings_from_connection(before)
    save(con)
    return answer


# ---- Share, import, telephone and cable modems --------------------------------------------------

@on_profile
def do_share(_client, con, _req):
    """The picture other devices scan, as rows of 0 and 1."""
    if not shutil.which("qrencode"):
        return {"kind": "qrencode"}
    sec = con.get_setting_wireless_security()
    word = psk(con) if sec else ""
    if sec and not word:
        return {"kind": "secret"}
    clean = lambda t: re.sub(r'([\\;,:"])', r"\\\1", t)
    w = con.get_setting_wireless()
    text = f"WIFI:T:{'WPA' if sec else 'nopass'};S:{clean(w.get_ssid().get_data().decode(errors='replace'))};" + (f"P:{clean(word)};" if word else "") + ("H:true;" if w.props.hidden else "") + ";"
    r = subprocess.run(["qrencode", "-t", "ASCII", "-m", "2", "-o", "-"], input=text, capture_output=True, text=True, timeout=5)
    return {"kind": "" if r.returncode == 0 else "other", "rows": ["".join("1" if c == "#" else "0" for c in line[::2]) for line in r.stdout.splitlines()]}


def saved_networks(client):
    for con in client.get_connections():
        ssid = ssid_of(con)
        if ssid is not None and con.get_setting_wireless().props.mode != "ap":
            yield con, ssid


def do_keep(_req):
    """{}: the saved Wi-Fi with its passwords, for the file that goes to another computer. NetworkManager may ask who is there."""
    client = NM.Client.new(None)
    nets, left = [], []
    for con, ssid in saved_networks(client):
        name, sec = ssid.decode(errors="replace"), con.get_setting_wireless_security()
        key = (sec.props.key_mgmt or "") if sec else "none"
        closed = key in ("wpa-psk", "sae")
        readable = not con.get_setting_802_1x() and (closed or key == "owe" or not sec)
        word = psk(con) if readable and closed else ""
        if not readable or closed and not word:
            left.append(name)
            continue
        nets.append({"ssid": base64.b64encode(ssid).decode(), "name": name, "key": key, "psk": word, "hidden": bool(con.get_setting_wireless().props.hidden)})
    return {"kind": "", "nets": nets, "left": left}


def do_bring(req):
    """{ nets: as do_keep gives them }: saved for this user alone. One of the same name that is here stays as it is."""
    client = NM.Client.new(None)
    here = {ssid for _, ssid in saved_networks(client)}
    told = []
    for net in req["nets"]:
        ssid = base64.b64decode(net["ssid"], validate=True)
        name = ssid.decode(errors="replace")
        if not 1 <= len(ssid) <= 32 or net["key"] not in ("none", "owe", "wpa-psk", "sae"):
            told.append({"name": name, "state": "failed"})
            continue
        if ssid in here:
            told.append({"name": name, "state": "there"})
            continue
        con = connection("802-11-wireless", name, wifi(ssid, net.get("hidden")), autoconnect=True)
        con.get_setting_connection().add_permission("user", pwd.getpwuid(os.getuid()).pw_name, None)
        if net["key"] != "none":
            con.add_setting(NM.SettingWirelessSecurity(key_mgmt=net["key"], psk=net["psk"] or None))
        try:
            add(client, con)
            here.add(ssid)
            told.append({"name": name, "state": "came"})
        except GLib.Error:
            told.append({"name": name, "state": "failed"})
    return {"kind": "", "nets": told}


def import_tunnel(path):
    """`nmcli connection import` saves it with autoconnect on, and NetworkManager brings it up in the same moment"""
    try:
        con = NM.conn_wireguard_import(path)
    except GLib.Error as e:
        return {"kind": "name" if "interface name" in e.message else "file", "vpn": "wireguard"}
    settings = con.get_setting_connection()
    settings.props.autoconnect = False
    add(NM.Client.new(None), con)
    return {"kind": "", "name": settings.get_id(), "uuid": settings.get_uuid(), "vpn": "wireguard"}


def do_import(req):
    """{ path } of a WireGuard (.conf) or OpenVPN (.ovpn) file. It does not start by itself."""
    path = req["path"]
    try:
        with open(path, errors="replace") as f:
            head = f.read(65536)
    except OSError:
        return {"kind": "file"}
    kind = "wireguard" if re.search(r"^\s*\[Interface\]", head, re.M | re.I) else "openvpn" if re.search(r"^\s*(remote|client|dev)\b", head, re.M) else ""
    if not kind:
        return {"kind": "file"}
    if kind == "wireguard":
        return import_tunnel(path)
    r = subprocess.run(["nmcli", "connection", "import", "type", kind, "file", path], capture_output=True, text=True, env={**os.environ, "LC_ALL": "C.UTF-8"}, timeout=30)
    made = re.search(r"'(.*)' \(([0-9a-f-]{36})\)", r.stdout)
    if r.returncode or not made:
        return {"kind": "plugin" if re.search(r"plugin|unknown VPN", r.stderr, re.I) else "file", "vpn": kind}
    subprocess.run(["nmcli", "connection", "modify", "uuid", made[2], "connection.autoconnect", "no"], capture_output=True, timeout=10)
    return {"kind": "", "name": made[1], "uuid": made[2], "vpn": kind}


def do_dial(req):
    """{ type: "pppoe", card, user, password } or { type: "gsm", apn, user, password, pin }"""
    client = NM.Client.new(None)
    user, word = req.get("user"), req.get("password") or ""
    if req["type"] == "pppoe":
        card = {"parent": req["card"]} if req.get("card") else {}
        con = connection("pppoe", req.get("name") or "PPPoE", NM.SettingPpp(), NM.SettingWired(), NM.SettingPppoe(username=req["user"], password=word, **card),
                         **({"interface_name": "ppp0"} if card else {}))
    else:
        apn = {"apn": req["apn"]} if req.get("apn") else {"auto_config": True}
        con = connection("gsm", req.get("name") or req.get("apn") or "Mobile",
                         NM.SettingGsm(**apn, pin=req.get("pin") or None, **({"username": user, "password": word} if user else {})))
    try:
        con.normalize()
        saved = add(client, con)
    except GLib.Error:
        return {"kind": "values"}
    answer = attempt(client, saved)
    if answer["kind"] == "":
        start_by_itself(saved, req)
    else:
        delete(saved)  # a wrong PIN three times locks the card
    return {**answer, "uuid": saved.get_uuid()}


# ---- Pages that ask for a sign-in ---------------------------------------------------------------

CHECK = "http://ping.archlinux.org/nm-check.txt"
PAUSED_BY_SECURITY = "muda-vpn"


def primary(client):
    """The card that carries the traffic, without the VPN on top: (device, active connection)"""
    for kind in (NM.DeviceType.ETHERNET, NM.DeviceType.WIFI):
        for ac in client.get_active_connections():
            for d in ac.get_devices():
                if d.get_device_type() == kind and ac.get_state() == NM.ActiveConnectionState.ACTIVATED and d.get_ip4_config():
                    return d, ac
    return None, None


def network_dns(device):
    options = device.get_dhcp4_config().get_options() if device.get_dhcp4_config() else {}
    return [a for a in options.get("domain_name_servers", "").split() if re.fullmatch(r"[\d.]+", a)]


def bound(kind, device):
    s = socket.socket(socket.AF_INET, kind)
    s.settimeout(4)
    s.setsockopt(socket.SOL_SOCKET, socket.SO_BINDTODEVICE, device.get_iface().encode() + b"\0")  # not through a VPN
    return s


def resolve(host, server, device):
    """The address of a name from the network's own server, past encrypted DNS."""
    query = struct.pack(">HHHHHH", os.getpid() & 0xFFFF, 0x100, 1, 0, 0, 0) + b"".join(bytes([len(p)]) + p.encode() for p in host.split(".")) + b"\0\0\1\0\1"
    with bound(socket.SOCK_DGRAM, device) as s:
        s.sendto(query, (server, 53))
        data = s.recv(1500)
    at, answers = len(query), struct.unpack(">H", data[6:8])[0]
    for _ in range(answers):
        while data[at] and data[at] < 0xC0:
            at += data[at] + 1
        at += 2 if data[at] >= 0xC0 else 1
        kind, _, _, size = struct.unpack(">HHIH", data[at:at + 10])
        at += 10
        if kind == 1 and size == 4:
            return socket.inet_ntoa(data[at:at + 4])
        at += size
    return ""


def check_uri(client):
    uri = client.connectivity_check_get_uri() or ""
    return uri if uri.startswith("http://") else CHECK


def do_probe(req):
    """NetworkManager found no internet: is it a page that asks for a sign-in, hidden by the DNS of this PC?"""
    client = NM.Client.new(None)
    if client.get_connectivity() == NM.ConnectivityState.PORTAL:
        return {"kind": "portal"}
    device, _ = primary(client)
    host, _, path = check_uri(client)[7:].partition("/")
    for server in network_dns(device) if device else []:
        try:
            address = resolve(host, server, device)
            if not address:
                continue
            with bound(socket.SOCK_STREAM, device) as s:
                s.connect((address, 80))
                s.sendall(f"GET /{path} HTTP/1.1\r\nHost: {host}\r\nConnection: close\r\n\r\n".encode())
                head = s.recv(4096).decode("latin-1")
        except (OSError, IndexError, struct.error):
            continue
        code = re.match(r"HTTP/1\.\d (\d{3})", head)
        if code and (code[1][0] == "3" or code[1] == "511" or code[1] == "200" and "NetworkManager is online" not in head):
            return {"kind": "portal"}
        return {"kind": "" if code and code[1] == "200" else "limited"}
    return {"kind": "limited"}


def own_dns(client, device, applied):
    """Something else than the servers of this network is asked, or it is asked encrypted."""
    theirs = set(network_dns(device))
    if not theirs:
        return False
    asked = {n for e in client.get_dns_configuration() or [] for n in e.get_nameservers()}
    c = applied.get_setting_connection()
    if asked - theirs - {a for a in asked if ":" in a} or int(c.props.dns_over_tls) > 0:
        return True
    encrypted = told(["busctl", "--system", "get-property", "org.freedesktop.resolve1", "/org/freedesktop/resolve1", "org.freedesktop.resolve1.Manager", "DNSOverTLS"])
    return bool(encrypted) and '"no"' not in encrypted


def reapply(device, con, version=0):
    wait_for(device, "reapply", con, version, 0)


def shell_lives():
    return os.path.exists(f"/proc/{stop['shell']}")


def wait_for_end(child):
    loop, left = GLib.MainLoop(), [stop["now"]]

    def look():
        if child.poll() is not None:
            loop.quit()
            return False
        if not shell_lives() and not left[0]:
            left[0] = True
            child.terminate()
        return True

    if stop["now"]:
        child.terminate()
    GLib.timeout_add_seconds(1, look)
    loop.run()


def through_security(guard, pause):
    """The page in the browser of Security, which alone gets out until the internet is there or its time is over.
    pause() comes after the yes of the administrator and before the browser."""
    child = subprocess.Popen(["python3", *guard], stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True)
    said = json.loads(child.stdout.readline() or "{}")
    if said.get("opened"):
        stop["tell"] = child.terminate
        try:
            pause()
        except BaseException:
            child.terminate()
            raise
        finally:
            child.stdin.close()
            wait_for_end(child)
        said = json.loads(child.stdout.readline() or "{}")
    return {"kind": "" if said.get("online") else "portal", "needless": bool(said.get("needless")), "why": "" if said.get("ok") else str(said.get("error") or "other")}


def do_portal(req):
    """{ title, note, vpnNote, vpn, resume, guard }: opens the page, and until the sign-in is done asks the DNS of this network
    and pauses the VPN. Only the running connection changes, not the saved one: whatever happens to us,
    the next connection is as before."""
    client = NM.Client.new(None)
    device, ac = primary(client)
    if not device:
        return {"kind": "gone"}
    paused, off, changed, original = [], [], False, None
    guard = req.get("guard")
    loop = GLib.MainLoop()
    stop["tell"] = loop.quit
    state = {"online": False}
    asked_to_pause = []
    tunnel = any(a.get_id() == PAUSED_BY_SECURITY for a in client.get_active_connections())

    def pause():
        asked_to_pause.append(True)
        say(step="pause")
        sys.stdin.read()
        vpns = [a for a in client.get_active_connections() if a.get_vpn() or a.get_connection_type() == "wireguard"]
        if guard and (vpns or tunnel or req.get("vpn")):
            say(step="resting")
        for vpn in vpns:
            if guard and vpn.get_id() == PAUSED_BY_SECURITY:
                continue
            paused.append(vpn.get_connection())
            wait_for(client, "deactivate_connection", vpn)

    try:
        if guard:
            return {**through_security(guard, pause), "off": off}
        pause()
        try:
            original, version = wait_for(device, "get_applied_connection", 0)
            if own_dns(client, device, original):
                plain = NM.SimpleConnection.new_clone(original)
                for s in (plain.get_setting_ip4_config(), plain.get_setting_ip6_config()):
                    if s:
                        s.clear_dns()
                        s.props.ignore_auto_dns = False
                        s.props.dns_priority = -1000  # below 0: nobody else is asked
                plain.get_setting_connection().props.dns_over_tls = 0
                reapply(device, plain, version)
                changed = True
        except GLib.Error:
            pass  # the page may still come up
        say(step="open", vpn=bool(paused), dns=changed)

        def look():
            if not shell_lives():
                loop.quit()

            def ready(c, result):
                try:
                    state["online"] = c.check_connectivity_finish(result) == NM.ConnectivityState.FULL
                except GLib.Error:
                    pass
                if state["online"]:
                    loop.quit()
            client.check_connectivity_async(None, ready)
            return True

        GLib.timeout_add_seconds(3, look)
        # The network went away: nothing left to wait for
        ac.connect("notify::state", lambda *_: loop.quit() if ac.get_state() >= NM.ActiveConnectionState.DEACTIVATING else None)
        if paused or req.get("vpn"):
            req["note"] = f"{req.get('note') or ''} {req.get('vpnNote') or ''}".strip()
        show_page(check_uri(client), req, loop)
        if not stop["now"]:
            loop.run()
    finally:
        stop.update(now=False, tell=None)  # what follows is done to the end
        if changed and device.get_active_connection() is not None:
            try:
                reapply(device, original)
            except GLib.Error:
                pass
        for con in paused:
            try:
                back = activate(client, con) == -1
            except GLib.Error:
                back = False
            if not back:
                off.append(con.get_id())
        # The VPN of a program of its own is started by the shell, unless the shell is gone
        if asked_to_pause and not shell_lives() and req.get("resume"):
            start_alone(req["resume"])
    return {"kind": "" if state["online"] else "portal", "off": off}


def show_page(uri, req, loop):
    """A small window that keeps nothing: no cookies, no history. Without WebKit the usual browser."""
    try:
        import gi
        gi.require_version("Gtk", "3.0")
        gi.require_version("WebKit2", "4.1")
        from gi.repository import Gtk, WebKit2
        if not Gtk.init_check()[0]:
            raise ValueError
    except (ImportError, ValueError):
        start_alone(["xdg-open", uri])
        GLib.timeout_add_seconds(600, loop.quit)
        return
    GLib.set_prgname("muda-network-page")
    win = Gtk.Window(title=req.get("title") or "Sign in", default_width=520, default_height=680)
    context = WebKit2.WebContext.new_ephemeral()
    context.connect("download-started", lambda _context, download: download.cancel())
    view = WebKit2.WebView.new_with_context(context)
    box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
    bar = Gtk.Label(label="", ellipsize=3, xalign=0, margin=8, selectable=True)
    note = Gtk.Label(label=req.get("note") or "", wrap=True, xalign=0, margin_start=8, margin_end=8, margin_bottom=8)
    box.pack_start(bar, False, False, 0)
    box.pack_start(note, False, False, 0)
    box.pack_start(view, True, True, 0)
    # The address stays in sight: the page belongs to whoever runs the network
    view.connect("notify::uri", lambda *_: bar.set_text(view.get_uri() or ""))

    def popup(_view, action):
        view.load_request(action.get_request())

    view.connect("create", popup)
    win.add(box)
    win.connect("destroy", lambda *_: loop.quit())
    win.show_all()
    view.load_uri(uri)


def apart():
    """The page puts DNS and VPN back at its end, also when the shell dies: a process of its own does it,
    this one only passes on the request to stop."""
    stop["shell"] = os.getppid()
    child = os.fork()
    if not child:
        os.setsid()
        return
    for s in (signal.SIGTERM, signal.SIGINT, signal.SIGHUP):
        signal.signal(s, lambda *_: os.kill(child, signal.SIGTERM))
    sys.exit(os.waitstatus_to_exitcode(os.waitpid(child, 0)[1]))


def main():
    try:
        req = json.loads(sys.stdin.readline())
        work = globals()["do_" + req["do"]]
    except (ValueError, KeyError, TypeError):
        sys.exit("network_helper: no request")
    try:
        if req["do"] == "portal":
            apart()
        if req["do"] != "cat":
            load()
        if req["do"] in ("signin", "password", "rescue", "dial", "portal"):
            stop_on_signal()
        answer = work(req)
    except (ImportError, ValueError) as e:
        answer = {"kind": "python" if isinstance(e, ImportError) or "Namespace" in str(e) else "other"}
    except Exception as e:  # noqa: BLE001 - its text could hold what was typed, so only the kind of error
        print(f"network_helper: {req['do']}: {type(e).__name__}", file=sys.stderr)
        answer = {"kind": "service" if GLib and isinstance(e, GLib.Error) else "other"}
    say(done=True, **answer)


if __name__ == "__main__":
    main()
