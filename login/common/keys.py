#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
# New: the greeter has no way to ask a layout for its letters; as labelsOf() in shell/plugin/src/Caelestia/Keyboard/virtualkeyboard.cpp does it.
"""Before the sign-in is drawn: which letters stand on the keys of each layout of this X, for the keyboard on the screen
(login/common/keys/Board.qml). Runs as root from the DisplayCommand of SDDM after pictures.py, installed by login/install.
Reads only the names of the layouts and the files of xkeyboard-config. Without its answer the board has US letters.

  keys.py              writes /run/muda-sign-in/Letters.qml
  keys.py LAYOUT       prints that of one layout
"""
import ctypes
import grp
import json
import os
import re
import subprocess
import sys

READY = "/run/muda-sign-in"
CODES = [*range(2, 14), *range(16, 28), *range(30, 42), *range(43, 54), 86]
DEAD = {"grave": 0x300, "acute": 0x301, "circumflex": 0x302, "tilde": 0x303, "macron": 0x304, "breve": 0x306, "abovedot": 0x307,
        "diaeresis": 0x308, "abovering": 0x30A, "doubleacute": 0x30B, "caron": 0x30C, "cedilla": 0x327, "ogonek": 0x328}


class Names(ctypes.Structure):
    _fields_ = [(name, ctypes.c_char_p) for name in ("rules", "model", "layout", "variant", "options")]


def library() -> ctypes.CDLL:
    lib = ctypes.CDLL("libxkbcommon.so.0")
    lib.xkb_context_new.restype = lib.xkb_keymap_new_from_names.restype = ctypes.c_void_p
    lib.xkb_keymap_new_from_names.argtypes = [ctypes.c_void_p, ctypes.POINTER(Names), ctypes.c_int]
    lib.xkb_keymap_key_get_syms_by_level.argtypes = [ctypes.c_void_p, *[ctypes.c_uint32] * 3, ctypes.POINTER(ctypes.POINTER(ctypes.c_uint32))]
    return lib


def written(lib: ctypes.CDLL, sym: int) -> str:
    word = ctypes.create_string_buffer(64)
    lib.xkb_keysym_get_name(sym, word, 64)
    name = word.value.decode()
    if name.startswith("dead_"):
        return chr(DEAD[name[5:]]) if name[5:] in DEAD else ""
    code = lib.xkb_keysym_to_utf32(sym)
    return chr(code) if code >= 32 and code != 127 else ""


def letters(lib: ctypes.CDLL, layout: str, variant: str) -> dict[int, list[str]]:
    names = Names(b"evdev", b"pc105", layout.encode(), variant.encode(), b"")
    keymap = lib.xkb_keymap_new_from_names(lib.xkb_context_new(0), ctypes.byref(names), 0)
    out: dict[int, list[str]] = {}
    for code in CODES if keymap else []:
        syms = ctypes.POINTER(ctypes.c_uint32)()
        out[code] = [written(lib, syms[0]) if lib.xkb_keymap_key_get_syms_by_level(keymap, code + 8, 0, level, ctypes.byref(syms)) == 1 else ""
                     for level in range(4)]
    return {code: levels for code, levels in out.items() if any(levels)}


def in_use() -> list[tuple[str, str]]:
    said = subprocess.run(["setxkbmap", "-query"], capture_output=True, text=True, timeout=2).stdout
    found = dict(re.findall(r"^(layout|variant):\s*([\w,-]*)$", said, re.M))
    layouts, variants = found.get("layout", "us").split(","), found.get("variant", "").split(",")
    return [(layout, variants[n] if n < len(variants) else "") for n, layout in enumerate(layouts[:4])]


def page(layouts: list[tuple[str, str]]) -> str:
    lib = library()
    return f"import QtQml\n\nQtObject {{\n    readonly property var layouts: {json.dumps([letters(lib, *one) or None for one in layouts])}\n}}\n"


def main() -> None:
    if len(sys.argv) > 1:
        print(page([(sys.argv[1], "")]), end="")
        return
    text = page(in_use())
    new = f"{READY}/.Letters.qml"
    with open(os.open(new, os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW, 0o600), "w") as file:
        file.write(text)
        os.fchown(file.fileno(), 0, grp.getgrnam("sddm").gr_gid)
        os.fchmod(file.fileno(), 0o640)
    os.rename(new, f"{READY}/Letters.qml")


if __name__ == "__main__":
    main()
