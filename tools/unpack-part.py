# SPDX-License-Identifier: GPL-3.0-or-later
# New: looked at tar --one-top-level and bsdtar -x; neither compares what is inside with a list.
# unpack-part.py FOLDER PART <TAR: a compiled part, packed by os/iso/release, into FOLDER. One name that does not belong
# into it refuses the whole
import re
import sys
import tarfile
from pathlib import Path

folder, part = Path(sys.argv[1]), sys.argv[2]
record = f"build/parts/{part.replace('/', '_')}"
places = ("build/prefix/", "build/plugins/", *([f"{part}/"] if part.startswith("plugins/") else []))


def belongs(name):
    return name.startswith(places) and not {"", ".", ".."} & set(name.split("/")) and name.isprintable()


def allowed(member):
    if member.name in (record, f"{record}.sum"):
        return member.isreg()
    beside = member.issym() and "/" not in member.linkname and member.linkname not in ("", ".", "..")
    return belongs(member.name) and (member.isreg() or beside)


names = []
with tarfile.open(fileobj=sys.stdin.buffer, mode="r|") as archive:
    for member in archive:
        if not allowed(member) or member.name in names:
            sys.exit(f"{member.name!r} does not belong into {part}")
        archive.extract(member, folder, filter="data")
        names.append(member.name)

lines = (folder / f"{record}.sum").read_text().splitlines()
if not all(re.fullmatch(r"[0-9a-f]{64}  .+", line) for line in lines):
    sys.exit(f"the list of {part} cannot be read")
if sorted(names) != sorted([record, f"{record}.sum", *(line[66:] for line in lines)]):
    sys.exit(f"the list of {part} and its files differ")
