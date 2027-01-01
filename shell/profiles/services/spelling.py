#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
# New: looked at the hunspell packages of Arch (a password for each, no Portuguese, Danish or Czech); the files are those of LibreOffice
"""The dictionaries that programs look words up in, in the user's own folder: no password, no package.

  spelling.py keep LANGUAGE...   fetches what is missing, takes away what is not named any more, tells programs of KDE.
                                 The first one is the language of the system
  spelling.py look LANGUAGE...   the same without asking the internet
      { ok, languages: [{ id, state }], can: [LANGUAGE] }   state: there, waiting (could not be fetched), none (nobody has one)

Languages are written as in /usr/share/i18n/SUPPORTED, without ".UTF-8". The list with the sums of the files: spelling.json,
made by tools/spelling-data. Who looks there: Sonnet (KDE) by itself, LibreOffice and Firefox through DICPATH (hypr/hyprland/env.lua).
A file that we did not fetch, or that is no longer as we fetched it, belongs to the user and is never touched.
"""

import hashlib
import json
import os
import re
import sys
import urllib.request
from pathlib import Path

sys.path.insert(0, os.environ.get("MUDA_MODULES_ROOT") or str(Path(__file__).resolve().parents[3] / "modules"))
import hooks  # noqa: E402

DATA = Path(os.environ.get("XDG_DATA_HOME") or Path.home() / ".local/share")
FOLDER = DATA / "hunspell"
SYSTEM = Path("/usr/share/hunspell")
NOTE = DATA / "muda/spelling/fetched.json"
SONNET = DATA / "muda/spelling/config/KDE/Sonnet.conf"
SUPPORTED = Path("/usr/share/i18n/SUPPORTED")
LIST = json.loads(Path(__file__).with_name("spelling.json").read_text())
LANGUAGE = re.compile(r"[a-z]{2,3}_[A-Z]{2}(@[a-z]+)?")
NEAREST_OF_SEVERAL = {"en": "en_GB", "es": "es_ES", "de": "de_DE", "pt": "pt_PT", "sv": "sv_SE"}
BCP47_TAGS = {"ca_ES@valencia": "ca_ES_valencia", "sr_RS@latin": "sr_Latn_RS"}


def dictionary(language):
    has = LIST["languages"]
    if language in has or "@" in language and not language.endswith("@euro"):
        return has.get(language)
    short = language.split("_")[0]
    kin = [name for name in has if name.split("_")[0] == short and "@" not in name]
    return has.get(language.removesuffix("@euro")) or has.get(short) or has.get(NEAREST_OF_SEVERAL.get(short) or (kin[0] if len(kin) == 1 else ""))


def tag(language):
    return BCP47_TAGS.get(language, language.split("@")[0])


def names(language):
    return [f"{tag(language)}.{kind}" for kind in ("dic", "aff")]


def git_sum(data):
    return hashlib.sha1(b"blob %d\0" % len(data) + data, usedforsecurity=False).hexdigest()


def fetch(path, sum_, size):
    ask = urllib.request.Request(LIST["from"] + urllib.request.quote(path), headers={"User-Agent": "muda-spelling/1"})
    with urllib.request.urlopen(ask, timeout=20) as answer:
        data = answer.read(size + 1)
    if git_sum(data) != sum_:
        raise OSError(f"{path} is not what it should be")
    return data


def noted():
    try:
        return json.loads(NOTE.read_text())
    except (OSError, ValueError):
        return {}


def changed_by_user(name, sum_):
    file = FOLDER / name
    return file.exists() and git_sum(file.read_bytes()) != sum_


def still_ours():
    """A pair of which the user changed one file is theirs, both files"""
    kept = noted()
    theirs = {Path(name).stem for name, sum_ in kept.items() if changed_by_user(name, sum_)}
    return {name: sum_ for name, sum_ in kept.items() if Path(name).stem not in theirs}


def note(ours):
    hooks.write(NOTE, json.dumps(ours, indent=1, sort_keys=True).encode())


def lay(fetched, sums, ours):
    """The old ones go and the new ones are noted first: after a cut in between they are missing, never files of the user"""
    for name in fetched:
        (FOLDER / name).unlink(missing_ok=True)
    ours |= sums
    note(ours)
    for name, data in fetched.items():
        hooks.write(FOLDER / name, data)


def state(language, ours, may_fetch):
    files = dictionary(language)
    both = names(language)
    there = all((FOLDER / name).is_file() for name in both)
    foreign = any((FOLDER / name).exists() and name not in ours for name in both)
    if foreign or not there and all((SYSTEM / name).is_file() for name in both):
        return "there"
    if not files:
        return "there" if there else "none"
    wanted = {name: files[name[-3:]] for name in both}
    if there and all(ours[name] == wanted[name][1] for name in both):
        return "there"
    if not may_fetch:
        return "there" if there else "waiting"
    try:
        fetched = {name: fetch(*wanted[name]) for name in both}
    except OSError:
        return "there" if there else "waiting"
    lay(fetched, {name: wanted[name][1] for name in both}, ours)
    return "there"


def drop_others(languages, ours):
    wanted = {name for language in languages for name in names(language)}
    gone = [name for name in ours if name not in wanted]
    for name in gone:
        (FOLDER / name).unlink(missing_ok=True)
        del ours[name]
    if gone:
        note(ours)


def tell_sonnet(languages):
    """Under the user's own ~/.config/KDE/Sonnet.conf, which wins key by key"""
    text = (f"[General]\ncheckerEnabledByDefault=true\ndefaultLanguage={tag(languages[0])}\n"
            f"preferredLanguages={', '.join(map(tag, languages))}\n").encode()
    if not SONNET.is_file() or SONNET.read_bytes() != text:
        hooks.write(SONNET, text)


def possible():
    try:
        lines = SUPPORTED.read_text().splitlines()
    except OSError:
        return []
    every = {line.split()[0].replace(".UTF-8", "") for line in lines if line.endswith(" UTF-8")}
    return sorted(language for language in every if LANGUAGE.fullmatch(language) and dictionary(language))


def look(*wanted):
    return keep(*wanted, may_fetch=False)


def keep(*wanted, may_fetch=True):
    languages = list(dict.fromkeys(wanted))
    if not languages or not all(map(LANGUAGE.fullmatch, languages)):
        raise ValueError("Not a language")
    ours = still_ours()
    tell_sonnet(languages)
    drop_others(languages, ours)
    return {"ok": True, "languages": [{"id": language, "state": state(language, ours, may_fetch)} for language in languages], "can": possible()}


if __name__ == "__main__":
    hooks.serve({"keep": keep, "look": look})
