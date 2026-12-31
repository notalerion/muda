#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""The wallpapers of list.json, from the release "wallpapers".

    get.py previews CACHE         the small pictures of all; prints their folder
    get.py one FOLDER PREVIEW     one of them into FOLDER/GROUP; prints JSON {path, folder: whether the group is new}
    get.py image LOCAL TO         into a system: from the folder LOCAL where they lie there, else from the release. Not those
                                  with "image": false, which are too large for it; the picker offers them

A file whose size or sum differs is thrown away, one that is there is never written over.
New: looked at modules/pointer/pointers.py (one archive, whole in the memory).
"""
import hashlib, json, os, re, sys, tarfile, tempfile, urllib.request
from pathlib import Path

HERE = Path(__file__).resolve().parent
LIST = json.loads((HERE / "list.json").read_text())
HOMES = re.search(r"^homes=\((.+)\)$", (HERE.parents[1] / "bin/muda").read_text(), re.M)[1].split()
HOMES = [home.removesuffix(".git") for home in HOMES if home.startswith("https://github.com/")]


def right(path, fact):
    if path.stat().st_size != fact["size"]:
        return False
    with path.open("rb") as f:
        return hashlib.file_digest(f, "sha256").hexdigest() == fact["sum"]


def from_home(file):
    """from the first home of Muda (bin/muda) that has it, also when that one has moved and only points to the new one"""
    for home in HOMES:
        try:
            return urllib.request.urlopen(f"{home}/releases/download/wallpapers/{file}", timeout=20)
        except OSError as e:
            trouble = e
    raise trouble


def fetch(fact, folder, local=None):
    """FOLDER/file, whole or not at all"""
    to = folder / fact["file"]
    if to.exists():
        return to
    folder.mkdir(parents=True, exist_ok=True)
    near = local / fact["file"] if local else None
    source = near.open("rb") if near and near.is_file() else from_home(fact["file"])
    handle, name = tempfile.mkstemp(prefix=".muda-", dir=folder)
    part = Path(name)
    try:
        with source, os.fdopen(handle, "wb") as f:
            left = fact["size"] + 1
            while left > 0 and (piece := source.read(min(left, 1 << 20))):
                f.write(piece)
                left -= len(piece)
        if not right(part, fact):
            raise ValueError(f"{fact['file']} is not the file of the list")
        part.chmod(0o644)
        try:
            os.link(part, to)
        except FileExistsError:
            pass
        except OSError:
            if not to.exists():
                os.rename(part, to)
    finally:
        part.unlink(missing_ok=True)
    return to


def previews(cache, local=None):
    folder = cache / LIST["previews"]["sum"][:16]
    if not folder.is_dir():
        tar = fetch(LIST["previews"], cache, local)
        with tempfile.TemporaryDirectory(prefix=".muda-", dir=cache) as new:
            with tarfile.open(tar) as t:
                t.extractall(Path(new, "p"), filter="data")
            try:
                os.rename(Path(new, "p"), folder)
            except OSError:
                if not folder.is_dir():
                    raise
        tar.unlink()
    return folder


def main(what, *args):
    if what == "previews":
        print(previews(Path(args[0])))
    elif what == "one":
        entry = next(e for e in LIST["wallpapers"] if e["preview"] == args[1])
        group = Path(args[0]) / entry["group"]
        fresh = not any(group.glob("*"))
        paths = [fetch(f, group) for f in entry["files"]]
        print(json.dumps({"path": str(paths[0]), "folder": fresh}))
    elif what == "image":
        local, to = Path(args[0]), Path(args[1])
        inside = [e for e in LIST["wallpapers"] if e.get("image", True)]
        for entry in inside:
            for f in entry["files"]:
                fetch(f, to / entry["group"], local)
        folder = previews(to, local)
        folder.chmod(0o755)
        os.rename(folder, to / "previews")
        (to / "list.json").write_text(json.dumps({**LIST, "wallpapers": inside}, ensure_ascii=False) + "\n")
    else:
        sys.exit(__doc__)


main(*sys.argv[1:])
