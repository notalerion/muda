#!/usr/bin/env python3
"""Keyboard layouts of the system, for services.layouts. Prints JSON.

  layouts.py list [L:V ...]     all of them, or only these: [{ layout, variant, name, lang }]
  layouts.py set L[:V] [...]    use these, now and at the next login
  layouts.py free L|V|O [...]   the keys that can write accents on all these keyboards (layouts, variants, options)

The names come from xkeyboard-config, in the user's language when it is there.
"""
import ctypes
import gettext
import os
import pathlib
import re
import subprocess
import sys
import xml.etree.ElementTree as ET

sys.path.insert(0, os.environ.get("MUDA_MODULES_ROOT") or str(pathlib.Path(__file__).resolve().parents[3] / "modules"))
import hooks  # noqa: E402

RULES = pathlib.Path("/usr/share/X11/xkb/rules/evdev.xml")
STATE = hooks.Kept(pathlib.Path(os.environ.get("XDG_STATE_HOME") or pathlib.Path.home() / ".local/state") / "muda" / "keyboard.json")


def every(wanted):
    tr = gettext.translation("xkeyboard-config", "/usr/share/locale", fallback=True).gettext
    out = []
    for layout in ET.parse(RULES).getroot().iter("layout"):
        top = layout.find("configItem")
        name = top.findtext("name")

        def entry(item, variant, languages):
            return {"layout": name, "variant": variant, "name": tr(item.findtext("description") or name),
                    "lang": languages[0] if languages else ""}

        own = [e.text for e in top.iter("iso639Id")]
        out.append(entry(top, "", own))
        for variant in layout.iter("variant"):
            item = variant.find("configItem")
            out.append(entry(item, item.findtext("name"), [e.text for e in item.iter("iso639Id")] or own))
    return sorted((e for e in out if not wanted or f"{e['layout']}:{e['variant']}" in wanted), key=lambda e: e["name"].lower())


def use(wanted):
    chosen = []
    for text in wanted[:4]:  # XKB takes four
        if not re.fullmatch(r"[\w-]+(:[\w-]*)?", text):
            raise ValueError("bad layout")
        layout, _, variant = text.partition(":")
        chosen.append({"layout": layout, "variant": variant})
    if not chosen:
        raise ValueError("at least one layout is needed")
    STATE.write({"layouts": chosen})
    names, variants = (",".join(c[k] for c in chosen) for k in ("layout", "variant"))
    subprocess.run(["hyprctl", "eval", f'hl.config({{ input = {{ kb_layout = "{names}", kb_variant = "{variants}" }} }})'],
                   stdout=subprocess.DEVNULL, check=True, timeout=5)


class Names(ctypes.Structure):
    _fields_ = [(field, ctypes.c_char_p) for field in ("rules", "model", "layout", "variant", "options")]


# https://xkbcommon.org/doc/current/group__keymap.html
def xkbcommon():
    lib = ctypes.CDLL("libxkbcommon.so.0")
    pointer, number, syms = ctypes.c_void_p, ctypes.c_uint32, ctypes.POINTER(ctypes.c_uint32)
    for name, answer, takes in (
        ("xkb_context_new", pointer, [ctypes.c_int]),
        ("xkb_keymap_new_from_names", pointer, [pointer, ctypes.POINTER(Names), ctypes.c_int]),
        ("xkb_keymap_num_layouts_for_key", number, [pointer, number]),
        ("xkb_keymap_key_get_syms_by_level", ctypes.c_int, [pointer, number, number, number, ctypes.POINTER(syms)]),
        ("xkb_keymap_unref", None, [pointer]),
        ("xkb_context_unref", None, [pointer]),
    ):
        function = getattr(lib, name)
        function.restype, function.argtypes = answer, takes
    return lib


ALT_R, CONTROL_R, MENU, CAPS_LOCK, COMPOSE = 0xFFEA, 0xFFE4, 0xFF67, 0xFFE5, 0xFF20
ACCENT_KEYS = {"ralt": (108, ALT_R), "rctrl": (105, CONTROL_R), "menu": (135, MENU), "caps": (66, CAPS_LOCK)}


def free(keyboards):
    lib = xkbcommon()
    context = lib.xkb_context_new(0)

    def says(layouts, variants, options, code):
        names = Names(None, None, layouts.encode(), variants.encode(), ",".join(options).encode())
        keymap = lib.xkb_keymap_new_from_names(context, ctypes.byref(names), 0)
        if not keymap:
            raise ValueError("the layout cannot be read")
        found = set()
        for group in range(lib.xkb_keymap_num_layouts_for_key(keymap, code)):
            syms = ctypes.POINTER(ctypes.c_uint32)()
            count = lib.xkb_keymap_key_get_syms_by_level(keymap, code, group, 0, ctypes.byref(syms))
            found.add(syms[0] if count == 1 else 0)
        lib.xkb_keymap_unref(keymap)
        return found

    def can(key, keyboard):
        layouts, variants, options = keyboard.split("|")
        others = [o for o in options.replace(" ", "").split(",")
                  if o and o.removeprefix("compose:") not in ACCENT_KEYS]
        code, unneeded = ACCENT_KEYS[key]
        return (says(layouts, variants, others, code) == {unneeded}
                and says(layouts, variants, [*others, f"compose:{key}"], code) == {COMPOSE})

    try:
        return [key for key in ACCENT_KEYS if all(can(key, keyboard) for keyboard in keyboards)]
    finally:
        lib.xkb_context_unref(context)


hooks.serve({
    "list": lambda *wanted: {"all": every(wanted)},
    "set": lambda *wanted: use(wanted),
    "free": lambda *names: {"free": free(names)},
}, ET.ParseError)
