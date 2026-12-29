#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Puts the tools into the right click menu of Dolphin (KDE service menus) and our search behind its search box.

Every file written is listed in filetools-files.json with its checksum; undo takes away only those, and only when nobody changed them.
"""
import hashlib
import json
import os
import shutil
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
DATA = Path(os.environ.get("XDG_DATA_HOME") or Path.home() / ".local/share")
CONFIG = Path(os.environ.get("MUDA_USER_DIR") or Path(os.environ.get("XDG_CONFIG_HOME") or Path.home() / ".config") / "muda")
STATE = Path(os.environ.get("MUDA_STATE_DIR") or Path(os.environ.get("XDG_STATE_HOME") or Path.home() / ".local/state") / "muda")
LIST = STATE / "filetools-files.json"
MENUS = "kio/servicemenus"
ALL = "all/allfiles;inode/directory;"
PICTURES = "image/jpeg;image/png;image/webp;image/avif;image/heif;image/heic;image/tiff;image/bmp;image/gif;image/jxl;"
ARCHIVES = ("application/zip;application/x-7z-compressed;application/vnd.rar;application/x-rar;application/x-tar;application/x-compressed-tar;"
            "application/x-bzip2-compressed-tar;application/x-bzip-compressed-tar;application/x-xz-compressed-tar;application/x-zstd-compressed-tar;application/x-lzma-compressed-tar;"
            "application/vnd.debian.binary-package;application/x-rpm;application/x-cpio;application/x-java-archive;")

# file: (mime types, extra lines, submenu, [(id, name, icon, what `open` is asked for)])
ENTRIES = {
    "rename": (ALL, "X-KDE-MinNumberOfUrls=2", "", [("rename", "Rename several…", "edit-rename", "rename")]),
    "picture": (PICTURES, "", "Picture", [("change", "Size, format…", "image-x-generic", "picture"), ("right", "Turn right", "object-rotate-right", "now turn-right"),
                                          ("left", "Turn left", "object-rotate-left", "now turn-left")]),
    "pdf": ("application/pdf;", "", "PDF", [("change", "Join, split…", "application-pdf", "pdf"), ("smaller", "Make smaller", "zoom-out", "now pdf-smaller")]),
    "media": ("video/*;audio/*;", "", "", [("change", "Change format, cut…", "video-x-generic", "media")]),
    "archive": (ARCHIVES, "", "", [("unpack", "Unpack here", "archive-extract", "now unpack"), ("look", "Look inside…", "package-x-generic", "archive")]),
    "pack": (ALL, "", "", [("pack", "Pack…", "archive-insert", "pack")]),
    "iso": ("application/vnd.efi.iso;application/x-cd-image;application/x-iso9660-image;", "", "", [("mount", "Open as a disc", "media-optical", "now mount")]),
    "using": (ALL, "", "", [("using", "What is using this?", "system-search", "using")]),
    "versions": (ALL, "X-KDE-MaxNumberOfUrls=1", "", [("versions", "Previous versions", "document-open-recent", "versions")]),
}


def have(name):
    return shutil.which(name) is not None


def plugin(name):
    return any((Path(d) / "kf6/kfileitemaction" / name).exists() for d in ("/usr/lib/qt6/plugins", "/usr/lib64/qt6/plugins"))


def wanted(name, profile):
    """default keeps Ark and KDE's own entries where they are; ours only fill gaps"""
    if name in ("archive", "pack"):
        return have("7z") and not (profile not in ("windows", "nothing") and have("ark"))
    return {"picture": have("vips") or have("magick"), "pdf": have("qpdf"), "media": have("ffmpeg"), "iso": have("udisksctl") and not plugin("mountisoaction.so"),
            "versions": (HERE.parent / "care").is_dir()}.get(name, True)


def menu(name, opener):
    mimes, extra, submenu, actions = ENTRIES[name]
    lines = ["[Desktop Entry]", "Type=Service", f"MimeType={mimes}", "X-KDE-Protocols=file",
             "X-KDE-Priority=TopLevel", f"Actions={''.join(a[0] + ';' for a in actions)}"]
    lines += [extra] if extra else []
    lines += [f"X-KDE-Submenu={submenu}"] if submenu else []
    for ident, label, icon, asked in actions:
        lines += ["", f"[Desktop Action {ident}]", f"Name={label}", f"Icon={icon}", f'Exec="{opener}" {asked} %F']
    return "\n".join(lines) + "\n"


def files(ask):
    """{ path: text } of everything that should be there. The paths lead to ~/.config/muda, never into a release"""
    opener = CONFIG / "filetools/open"
    out = {opener: "#!/bin/sh\n# muda: the module filetools of the release in use\n"
                   'share=${MUDA_SHARE:-${XDG_DATA_HOME:-$HOME/.local/share}/muda}\n'
                   'for dir in "$MUDA_MODULES_ROOT" "${MUDA_RELEASE:+$MUDA_RELEASE/modules}" "$share/current/modules"; do\n'
                   '    [ -x "$dir/filetools/open" ] && exec "$dir/filetools/open" "$@"\ndone\n'}
    if ask.get("settings", {}).get("menu_entries", True):
        for name in ENTRIES:
            if not wanted(name, ask.get("profile", "")):
                continue
            out[DATA / MENUS / f"muda-{name}.desktop"] = menu(name, opener)
            if name == "pack" and ask.get("profile") in ("windows", "nothing"):
                # Read by the Dolphin of modules/files only: Ark's entries would say the same as ours
                out[CONFIG / f"files/profiles/{ask['profile']}/config/kservicemenurc"] = "[Show]\ncompressfileitemaction=false\nextractfileitemaction=false\n"
    # Dolphin looks here before /usr/share. Its own script starts a converter for every document it meets
    out[DATA / "kio_filenamesearch/kio-filenamesearch-grep"] = (HERE / "dolphin-search").read_text()
    return out


def checksum(data):
    return hashlib.sha256(data).hexdigest()


def known():
    try:
        return json.loads(LIST.read_text())["files"]
    except (OSError, ValueError, KeyError):
        return {}


def take_back(keep=()):
    for name, was in known().items():
        path = Path(name)
        if path in keep or path.is_symlink() or not path.is_file() or checksum(path.read_bytes()) != was:
            continue
        path.unlink()
        for folder in (path.parent, path.parent.parent):
            try:
                folder.rmdir()  # only when empty
            except OSError:
                break


def apply(ask):
    new, before, now = files(ask), known(), {}
    take_back(keep=new)
    for path, text in new.items():
        data = text.encode()
        # Not from us, or changed by the user since
        if path.is_symlink() or path.exists() and path.read_bytes() != data and checksum(path.read_bytes()) != before.get(str(path)):
            print(f"{path} is not ours and stays", file=sys.stderr)
            continue
        path.parent.mkdir(parents=True, exist_ok=True)
        fresh = path.with_name(path.name + ".new")
        fresh.write_bytes(data)
        fresh.chmod(0o755)  # KDE runs entries of a home folder only when they may be run
        fresh.replace(path)
        now[str(path)] = checksum(data)
    STATE.mkdir(parents=True, exist_ok=True)
    LIST.write_text(json.dumps({"version": 1, "files": now}, indent=1))


if __name__ == "__main__":
    try:
        given = json.loads(sys.stdin.read() or "{}")
    except ValueError:
        given = {}
    if sys.argv[1:] == ["undo"]:
        take_back()
        LIST.unlink(missing_ok=True)
    else:
        apply(given)
