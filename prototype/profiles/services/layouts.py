#!/usr/bin/env python3
"""Keyboard layouts of the system, for services.layouts. Prints JSON.

  layouts.py list               all of them: [{ layout, variant, name, lang, mark }]
  layouts.py set L[:V] [...]    use these, now and at the next login

The names come from xkeyboard-config, in the user's language when it is there.
Same file in shell/profiles/services and prototype/profiles/services.
"""
import gettext
import json
import os
import pathlib
import re
import subprocess
import sys
import xml.etree.ElementTree as ET

RULES = pathlib.Path("/usr/share/X11/xkb/rules/evdev.xml")
STATE = pathlib.Path(os.environ.get("XDG_STATE_HOME") or pathlib.Path.home() / ".local/state") / "muda" / "keyboard.json"


def every():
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
    return sorted(out, key=lambda e: e["name"].lower())


def use(wanted):
    chosen = []
    for text in wanted[:4]:  # XKB takes four
        if not re.fullmatch(r"[\w-]+(:[\w-]*)?", text):
            raise ValueError("bad layout")
        layout, _, variant = text.partition(":")
        chosen.append({"layout": layout, "variant": variant})
    if not chosen:
        raise ValueError("at least one layout is needed")
    STATE.parent.mkdir(parents=True, exist_ok=True)
    new = STATE.with_suffix(".new")
    new.write_text(json.dumps({"layouts": chosen}) + "\n")
    new.replace(STATE)
    names, variants = (",".join(c[k] for c in chosen) for k in ("layout", "variant"))
    subprocess.run(["hyprctl", "eval", f'hl.config({{ input = {{ kb_layout = "{names}", kb_variant = "{variants}" }} }})'],
                   stdout=subprocess.DEVNULL, check=True, timeout=5)


try:
    if sys.argv[1:2] == ["set"]:
        use(sys.argv[2:])
        print(json.dumps({"ok": True}))
    else:
        print(json.dumps({"ok": True, "all": every()}, ensure_ascii=False))
except (OSError, ValueError, ET.ParseError, subprocess.SubprocessError) as error:
    print(json.dumps({"ok": False, "error": str(error)}))
