#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Reads and writes one text file for Notepad, keeping its encoding, line ends, group and permissions.

  textfile.py read PATH                       -> JSON { text, encoding, eol, stamp } or { error }
  textfile.py write PATH ENCODING EOL STAMP BASE ALL LENGTH
                                              text on stdin -> JSON { stamp } or { error } or { changed }

STAMP is what read or the last write said; when the file is different on disk now, nothing is
written and { changed: true } comes back. "" writes a new file, "any" writes in any case.
BASE is the file the text was read from, or "": its lines keep the line ends they have there, EOL is
for the others. ALL is 1 when the user picked EOL for the whole file. LENGTH is that of the text in
UTF-16 units, as QML counts; a text that did not come whole is not written.
"""
import codecs
import difflib
import json
import os
import re
import stat
import sys
import tempfile

LIMIT = 32 * 1024 * 1024
CODECS = {"UTF-8": "utf-8", "UTF-8 with BOM": "utf-8-sig", "UTF-16 LE": "utf-16-le", "UTF-16 BE": "utf-16-be", "ANSI": "cp1252"}
EOLS = {"LF": "\n", "CRLF": "\r\n", "CR": "\r"}
# Everything the text field gives back as an ordinary line end
ENDS = re.compile("(\r\n|[\n\r\u2029\ufdd0\ufdd1])")


def stamp(path):
    s = os.stat(path)
    return f"{s.st_ino}:{s.st_size}:{s.st_mtime_ns}"


def decode(raw):
    if raw.startswith(codecs.BOM_UTF8):
        return raw.decode("utf-8-sig"), "UTF-8 with BOM"
    if raw.startswith(codecs.BOM_UTF16_LE):
        return raw[2:].decode("utf-16-le"), "UTF-16 LE"
    if raw.startswith(codecs.BOM_UTF16_BE):
        return raw[2:].decode("utf-16-be"), "UTF-16 BE"
    if b"\0" in raw:
        raise ValueError("this is not a text file")
    try:
        return raw.decode("utf-8"), "UTF-8"
    except UnicodeDecodeError:
        try:
            return raw.decode("cp1252"), "ANSI"
        except UnicodeDecodeError:
            raise ValueError("the encoding of this file is not known") from None


def read(path):
    if not stat.S_ISREG(os.stat(path).st_mode):
        raise ValueError("this is not a file")
    if os.path.getsize(path) > LIMIT:
        raise ValueError("the file is larger than 32 MB")
    before = stamp(path)
    with open(path, "rb") as f:
        text, encoding = decode(f.read())
    crlf = text.count("\r\n")
    kinds = {"LF": text.count("\n") - crlf, "CRLF": crlf, "CR": text.count("\r") - crlf}
    eol = max(kinds, key=kinds.get)     # the most common one, for new lines
    return {"text": text.replace("\r\n", "\n").replace("\r", "\n"), "encoding": encoding, "eol": eol, "stamp": before}


def with_ends(text, eol, base, convert):
    """The text with its line ends: those of the same lines in the file base, eol for the others."""
    try:
        with open(base, "rb") as f:
            parts = ENDS.split(decode(f.read())[0])
    except (OSError, ValueError):
        parts = [""]
    old, ends = parts[::2], parts[1::2]
    if convert:
        ends = [eol if e in EOLS.values() else e for e in ends]
    if all(e == eol for e in ends):
        return text.replace("\n", eol)
    new = text.split("\n")
    ends.append(None)
    found = [None] * len(new)
    # What is the same at both ends needs no search
    top, least = 0, min(len(old), len(new))
    while top < least and old[top] == new[top]:
        top += 1
    tail = 0
    while tail < least - top and old[-1 - tail] == new[-1 - tail]:
        tail += 1
    found[:top] = ends[:top]
    if tail:
        found[-tail:] = ends[-tail:]
    a, b = old[top:len(old) - tail], new[top:len(new) - tail]
    for _, a1, a2, b1, b2 in difflib.SequenceMatcher(None, a, b).get_opcodes():
        for n in range(1, min(a2 - a1, b2 - b1) + 1):       # a line that was edited keeps its end too
            found[top + b2 - n] = ends[top + a2 - n]
    return "".join(line + (end or eol) for line, end in zip(new[:-1], found)) + new[-1]


def write(path, encoding, eol, known, base, convert, length):
    text = sys.stdin.buffer.read().decode("utf-8")
    if len(text.encode("utf-16-le")) != 2 * int(length):
        raise ValueError("the text did not arrive whole")
    try:
        raw = with_ends(text, EOLS[eol], base, convert == "1").encode(CODECS[encoding])
    except UnicodeEncodeError:
        return {"error": "some characters do not exist in this encoding; save it as UTF-8", "encoding": True}
    if encoding == "UTF-16 LE":
        raw = codecs.BOM_UTF16_LE + raw
    elif encoding == "UTF-16 BE":
        raw = codecs.BOM_UTF16_BE + raw
    path = os.path.realpath(path)       # a link stays a link
    there = os.path.exists(path)
    if there and not stat.S_ISREG(os.stat(path).st_mode):
        raise ValueError("this is not a file")
    if known != "any" and (stamp(path) if there else "") != known:
        return {"changed": True}
    old = os.stat(path) if there else None
    # Aside and then into place, so a full disk never leaves half a file. Not where that would
    # take the file away from its owner, its other names, or a folder that takes no new files
    aside = os.access(os.path.dirname(path), os.W_OK) and (old is None or old.st_uid == os.getuid() and old.st_nlink == 1)
    if aside and old and not os.access(path, os.W_OK):
        raise PermissionError(13, "Permission denied")
    if aside:
        fd, tmp = tempfile.mkstemp(prefix=".notepad-", dir=os.path.dirname(path))
        try:
            if old and os.fstat(fd).st_gid != old.st_gid:
                os.chown(tmp, -1, old.st_gid)
        except OSError:                 # not a group of ours: only the file itself can keep it
            os.close(fd)
            os.unlink(tmp)
            aside = False
    if aside:
        try:
            with os.fdopen(fd, "wb") as f:
                f.write(raw)
                f.flush()
                os.fsync(f.fileno())
            if old:
                try:
                    names = os.listxattr(path)
                except OSError:         # a file system without attributes
                    names = []
                for name in names:
                    try:
                        os.setxattr(tmp, name, os.getxattr(path, name))
                    except OSError:
                        pass
                os.chmod(tmp, stat.S_IMODE(old.st_mode))
            else:
                mask = os.umask(0)
                os.umask(mask)
                os.chmod(tmp, 0o666 & ~mask)
            os.replace(tmp, path)
        except BaseException:
            os.unlink(tmp)
            raise
    else:
        with open(path, "wb") as f:
            f.write(raw)
            f.flush()
            os.fsync(f.fileno())
    return {"stamp": stamp(path)}


try:
    result = read(sys.argv[2]) if sys.argv[1] == "read" else write(*sys.argv[2:9])
except FileNotFoundError:
    result = {"error": "the file does not exist", "missing": True}
except OSError as e:
    result = {"error": e.strerror or str(e)}
except ValueError as e:
    result = {"error": str(e)}
print(json.dumps(result))
