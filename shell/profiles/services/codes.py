#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
# New: looked at zbar (https://github.com/mchehab/zbar), which reads the codes; this only says what kind each one is
"""QR codes in a picture. What they say comes from outside: it is cleaned, limited and never run.

  codes.py look              { ok, ready, download }: whether zbar is installed, else the bytes to load, 0: not known
  codes.py install ENGINE    lines { phase, progress }, then { ok, error }; ENGINE is build/plugins/muda-store
"""

import base64
import io
import re
import shutil
import subprocess
import unicodedata
from pathlib import Path
from urllib.parse import parse_qsl, urlsplit
from xml.etree import ElementTree

import store_list

LIST = Path(__file__).resolve().with_name("codes-programs.json")
READER = "zbarimg"
MOST_CODES = 8
MOST_LETTERS = 4096
LONGEST_LINK = 2048
SECONDS = 20
SPACE = "{http://zbar.sourceforge.net/2008/barcode}"
READ_IN_TWO_WAYS = {"\u00df", "\u03c2"}  # https://www.unicode.org/reports/tr46/#Deviations
MAIL_FIELDS = {"subject", "body", "cc"}


def ready():
    return shutil.which(READER) is not None


def found_in(picture):
    """[(what it says, (left, top, right, bottom))] of a grey picture"""
    data = io.BytesIO()
    picture.save(data, "PPM")
    try:
        run = subprocess.run([READER, "-q", "--xml", "--nodbus", "-Sdisable", "-Sqrcode.enable", "-Stest-inverted", "-"],
                             input=data.getvalue(), capture_output=True, timeout=SECONDS)
        symbols = ElementTree.fromstring(run.stdout).iter(f"{SPACE}symbol") if run.stdout.strip() else []
    except (OSError, subprocess.TimeoutExpired, ElementTree.ParseError):
        return []
    return [(said_by(symbol), box_of(symbol)) for symbol in symbols]


def said_by(symbol):
    data = symbol.find(f"{SPACE}data")
    text = data.text or ""
    return base64.b64decode(text).decode("utf-8", "replace") if data.get("format") == "base64" else text


def box_of(symbol):
    polygon = symbol.find(f"{SPACE}polygon")
    points = [tuple(int(v) for v in p.split(",")) for p in (polygon.get("points") if polygon is not None else "").split()]
    if not points:
        return None
    across, down = zip(*points)
    return min(across), min(down), max(across), max(down)


def without(picture, boxes):
    """The same picture with the codes painted over, or their squares are read as letters"""
    clear = picture.copy()
    for left, top, right, bottom in filter(None, boxes):
        edge = max(4, (right - left) // 12)
        box = (max(0, left - edge), max(0, top - edge), min(picture.width, right + edge), min(picture.height, bottom + edge))
        clear.paste(picture.getpixel(box[:2]), box)
    return clear


def cleaned(text):
    lines = re.sub(r"\r\n?|[\u2028\u2029]", "\n", text).replace("\t", " ")
    return "".join(c for c in lines if c == "\n" or unicodedata.category(c)[0] != "C").strip()


def told(texts):
    kinds = [kind_of(text) for text in dict.fromkeys(texts)]
    return [kind for kind in kinds if kind["kind"] != "text" or kind["text"]][:MOST_CODES]


def kind_of(text):
    if re.match(r"\s*WIFI:", text, re.I):
        return wifi(text.strip())
    address = text.strip()
    host = host_of(address)
    if host:
        return {"kind": "mail" if address.lower().startswith("mailto:") else "link", "text": address, "host": host}
    plain = cleaned(text)
    return {"kind": "text", "text": plain[:MOST_LETTERS], "cut": len(plain) > MOST_LETTERS}


def host_of(address):
    """The computer an address leads to, "" for what is not offered to be opened"""
    if len(address) > LONGEST_LINK or address != cleaned(address) or re.search(r"""[\s\\"<>^`{|}]""", address):
        return ""
    try:
        if re.match(r"https?://", address, re.I):
            return named(urlsplit(address).hostname or "")
        if re.match(r"mailto:", address, re.I):
            parts = urlsplit(address)
            fields = {name.lower() for name, _ in parse_qsl(parts.query, keep_blank_values=True)}
            one = re.fullmatch(r"[\w.+-]+@([^@,;%]+)", parts.path)
            return named(one[1]) if one and fields <= MAIL_FIELDS else ""
    except ValueError:
        pass
    return ""


def named(host):
    """As the network knows it: letters that only look like others are seen as xn--"""
    if ":" in host:
        return host if re.fullmatch(r"[0-9a-f:.]+", host) else ""
    if READ_IN_TWO_WAYS & set(host.lower()):
        return ""
    host = host.encode("idna").decode()
    return host if re.fullmatch(r"[A-Za-z0-9._-]+", host) else ""


SECURITY = {"": "wpa-psk", "WPA": "wpa-psk", "WPA2": "wpa-psk", "WPA/WPA2": "wpa-psk", "WPA3": "sae", "SAE": "sae"}


def wifi(text):
    fields = {name.upper(): re.sub(r"\\(.)", r"\1", value) for name, value in re.findall(r"([A-Za-z0-9]+):((?:\\.|[^;\\])*)(?:;|$)", text[5:])}
    ssid, password, sort = fields.get("S", ""), fields.get("P", ""), fields.get("T", "").upper()
    open_ = sort == "NOPASS" or not sort and not password
    security = "none" if open_ else SECURITY.get(sort, "")
    usable = bool(ssid) and len(ssid.encode("utf-8", "replace")) <= 32 and ssid == cleaned(ssid) and "\n" not in ssid and not ssid.startswith("-")
    fits = open_ or 8 <= len(password) <= 64 and password.isprintable()
    can = bool(usable and fits and security)
    return {"kind": "wifi", "ssid": cleaned(ssid)[:32].replace("\n", " "), "password": password if can and not open_ else "", "security": security,
            "hidden": fields.get("H", "").lower() == "true", "usable": can}


DO = {"look": lambda: store_list.look(LIST), "install": lambda engine: store_list.install(engine, LIST)}

if __name__ == "__main__":
    store_list.hooks.serve(DO)
