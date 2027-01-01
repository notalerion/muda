#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Puts the tools into the right click menu of Dolphin (KDE service menus) and our search behind its search box.

Every file written is listed in filetools-files.json with its checksum; undo takes away only those, and only when nobody changed them.
"""
import hashlib
import shutil
import subprocess
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
import hooks  # noqa: E402
import programs  # noqa: E402

HERE = Path(__file__).resolve().parent
DATA = hooks.xdg("DATA")
CONFIG = hooks.config_dir()
LIST = hooks.state_dir() / "filetools-files.json"
MENUS = "kio/servicemenus"
APPIMAGE = "application/x-muda-appimage;application/vnd.appimage;application/x-iso9660-appimage;"
PROGRAMS = (APPIMAGE + "application/x-msdownload;application/vnd.microsoft.portable-executable;application/x-dosexec;application/x-ms-ne-executable;"
            "application/x-msi;application/vnd.debian.binary-package;application/x-rpm;application/vnd.flatpak.ref;")
# KDE starts every kind of application/x-executable itself: https://github.com/KDE/kio/blob/master/src/gui/openurljob.cpp (handleBinaries)
APPIMAGE_TYPE = """<?xml version="1.0" encoding="UTF-8"?>
<mime-info xmlns="http://www.freedesktop.org/standards/shared-mime-info">
  <mime-type type="application/x-muda-appimage">
    <comment>Program (AppImage)</comment>
    <icon name="application-vnd.appimage"/>
    <generic-icon name="application-x-executable"/>
    <glob pattern="*.appimage" weight="90"/>
  </mime-type>
</mime-info>
"""
FILES = "all/allfiles;"
ALL = f"{FILES}inode/directory;"
PICTURES = "image/jpeg;image/png;image/webp;image/avif;image/heif;image/heic;image/tiff;image/bmp;image/gif;image/jxl;"
ARCHIVES = ("application/zip;application/x-7z-compressed;application/vnd.rar;application/x-rar;application/x-tar;application/x-compressed-tar;"
            "application/x-bzip2-compressed-tar;application/x-bzip-compressed-tar;application/x-xz-compressed-tar;application/x-zstd-compressed-tar;application/x-lzma-compressed-tar;"
            "application/vnd.debian.binary-package;application/x-rpm;application/x-cpio;application/x-java-archive;")

# file: (mime types, extra lines, submenu, [(id, name, icon, what `open` is asked for)])
ENTRIES = {
    "rename": (ALL, "X-KDE-MinNumberOfUrls=2", "", [("rename", "Rename several…", "edit-rename", "rename")]),
    "picture": (PICTURES, "", "Picture", [("change", "Size, format…", "image-x-generic", "picture"), ("right", "Turn right", "object-rotate-right", "now turn-right"),
                                          ("left", "Turn left", "object-rotate-left", "now turn-left")]),
    "background": ("image/jpeg;image/png;image/webp;image/avif;image/heif;image/heic;", "X-KDE-MaxNumberOfUrls=1", "Picture",
                   [("background", "Set as background", "preferences-desktop-wallpaper", "now background")]),
    "pdf": ("application/pdf;", "", "PDF", [("change", "Join, split…", "application-pdf", "pdf"), ("smaller", "Make smaller", "zoom-out", "now pdf-smaller")]),
    "media": ("video/*;audio/*;", "", "", [("change", "Change format, cut…", "video-x-generic", "media")]),
    "archive": (ARCHIVES, "", "", [("unpack", "Unpack here", "archive-extract", "now unpack"), ("look", "Look inside…", "package-x-generic", "archive")]),
    "pack": (ALL, "", "", [("pack", "Pack…", "archive-insert", "pack")]),
    "iso": ("application/vnd.efi.iso;application/x-cd-image;application/x-iso9660-image;", "", "", [("mount", "Open as a disc", "media-optical", "now mount")]),
    "program": (APPIMAGE, "X-KDE-MaxNumberOfUrls=1", "", [("keep", "Keep in Start…", "application-x-executable", "program")]),
    "mail": (FILES, "", "", [("mail", "Send by mail", "mail-send", "mail")]),
    "using": (ALL, "", "", [("using", "What is using this?", "system-search", "using")]),
    "versions": (ALL, "X-KDE-MaxNumberOfUrls=1", "", [("versions", "Previous versions", "document-open-recent", "versions")]),
}

# KDE and gio give a type without a program to that of its parent (zip: Ark, text: Kate); octet-stream is the parent of the rest:
# https://specifications.freedesktop.org/shared-mime-info-spec/latest/ar01s02.html#subclassing
UNOPENED = [
    *(f"application/vnd.openxmlformats-officedocument.{k}" for k in (
        "wordprocessingml.document", "wordprocessingml.template", "spreadsheetml.sheet", "spreadsheetml.template",
        "presentationml.presentation", "presentationml.slideshow", "presentationml.template")),
    *(f"application/vnd.oasis.opendocument.{k}" for k in ("text", "spreadsheet", "presentation", "graphics", "formula", "database")),
    "application/msword", "application/vnd.ms-excel", "application/vnd.ms-powerpoint", "application/vnd.ms-publisher", "application/vnd.ms-works", "application/rtf",
    "application/vnd.ms-word.document.macroEnabled.12", "application/vnd.ms-excel.sheet.macroEnabled.12", "application/vnd.ms-powerpoint.presentation.macroEnabled.12",
    "application/vnd.ms-visio.drawing.main+xml", "application/vnd.ms-xpsdocument",
    "application/vnd.apple.pages", "application/vnd.apple.numbers", "application/vnd.apple.keynote",
    "application/epub+zip", "application/x-mobipocket-ebook", "application/vnd.amazon.mobi8-ebook", "application/x-fictionbook+xml",
    "application/vnd.comicbook+zip", "application/vnd.comicbook-rar",
    "image/vnd.adobe.photoshop", "application/x-bittorrent", "font/ttf", "font/otf", "font/collection", "application/octet-stream",
]
ASKER = DATA / "applications/muda-open-or-ask.desktop"
LINKS = ["mailto", "tel", "callto", "sms", "smsto", "sip", "magnet", "webcal", "webcals", "geo", "steam", "zoommtg", "matrix", "xmpp", "irc", "ircs", "tg", "whatsapp", "discord", "spotify", "feed"]
LINK_ASKER = DATA / "applications/muda-open-link.desktop"
FIRST = "InitialPreference=100"
WEBMAIL = HERE.parent.parent / "shell/assets/webmail.json"


def hidden(name, icon, call, mimes="", last="InitialPreference=0"):
    """An entry for a kind of file or link, in no list. KDE takes the one with the highest InitialPreference, the others the one of
    the home folder; what the user chose goes before both"""
    return (f"[Desktop Entry]\nType=Application\nName={name}\nIcon={icon}\nNoDisplay=true\nExec={call}\n"
            + (f"MimeType={mimes}\n" if mimes else "") + f"{last}\n")


def web_mails(opener):
    """No MimeType: only who chose one gets it. X-Muda-CanOpen is read by shell/modules/nexus/apps.py"""
    mails = (hooks.read_json(WEBMAIL) or {}).get("mails", [])
    return {DATA / f"applications/muda-mail-{m['id']}.desktop":
            hidden(m["name"], "internet-mail", f'"{opener}" web-mail {m["id"]} %u', last=f"Comment={m['site']}\nX-Muda-CanOpen=x-scheme-handler/mailto;") for m in mails}


def have(name):
    return shutil.which(name) is not None


def plugin(name):
    return any((Path(d) / "kf6/kfileitemaction" / name).exists() for d in ("/usr/lib/qt6/plugins", "/usr/lib64/qt6/plugins"))


def own_dolphin(ask):
    """The style whose Dolphin modules/files lays down, where Ark's entries can be hidden; empty when there is none"""
    folders = (CONFIG / "modules/files/styles", HERE.parent / "files/styles")
    return hooks.first_with(hooks.styles_of(ask), lambda style: any((folder / style).is_dir() for folder in folders))


def wanted(name, dolphin):
    """Without a Dolphin of our own, Ark and KDE's own entries stay where they are; ours only fill gaps"""
    if name in ("archive", "pack"):
        return have("7z") and (bool(dolphin) or not have("ark"))
    return {"picture": have("vips"), "background": have("vips"), "pdf": have("qpdf"), "media": have("ffmpeg"), "iso": have("udisksctl") and not plugin("mountisoaction.so"),
            "versions": (HERE.parent / "care").is_dir()}.get(name, True)


def menu(name, opener, words):
    """words: { action: its name } of the style, where it has another one"""
    mimes, extra, submenu, actions = ENTRIES[name]
    lines = ["[Desktop Entry]", "Type=Service", f"MimeType={mimes}", "X-KDE-Protocols=file",
             "X-KDE-Priority=TopLevel", f"Actions={''.join(a[0] + ';' for a in actions)}"]
    lines += [extra] if extra else []
    lines += [f"X-KDE-Submenu={submenu}"] if submenu else []
    for ident, label, icon, asked in actions:
        lines += ["", f"[Desktop Action {ident}]", f"Name={hooks.desktop_value(words.get(ident, label))}", f"Icon={icon}", f'Exec="{opener}" {asked} %F']
    return "\n".join(lines) + "\n"


def tell_the_desktop():
    for command, folder in (("update-mime-database", DATA / "mime"), ("update-desktop-database", DATA / "applications")):
        if have(command) and folder.is_dir():
            subprocess.run([command, str(folder)], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=4, check=False)


def files(ask):
    """{ path: text } of everything that should be there. The paths lead to ~/.config/muda, never into a release"""
    opener = CONFIG / "filetools/open"
    out = {opener: "#!/bin/sh\n# muda: the module filetools of the release in use\n"
                   'share=${MUDA_SHARE:-${XDG_DATA_HOME:-$HOME/.local/share}/muda}\n'
                   'for dir in "$MUDA_MODULES_ROOT" "${MUDA_RELEASE:+$MUDA_RELEASE/modules}" "$share/current/modules"; do\n'
                   '    [ -x "$dir/filetools/open" ] && exec "$dir/filetools/open" "$@"\ndone\n'}
    if ask.get("settings", {}).get("menu_entries", True):
        dolphin, words = own_dolphin(ask), hooks.profile_says(hooks.styles_of(ask), "menu")
        for name in ENTRIES:
            if not wanted(name, dolphin):
                continue
            out[DATA / MENUS / f"muda-{name}.desktop"] = menu(name, opener, words)
            if name == "pack" and dolphin:
                # Read by the Dolphin of modules/files only: Ark's entries would say the same as ours
                out[CONFIG / f"files/profiles/{dolphin}/config/kservicemenurc"] = "[Show]\ncompressfileitemaction=false\nextractfileitemaction=false\n"
    out[DATA / "applications/muda-downloaded.desktop"] = hidden("Downloaded program", "application-x-executable", f'"{opener}" start %f', PROGRAMS, FIRST)
    out[DATA / "mime/packages/muda-programs.xml"] = APPIMAGE_TYPE
    out |= programs.entries()
    out[ASKER] = hidden("Choose another app", "system-search", f'"{opener}" or-ask %f', "".join(k + ";" for k in UNOPENED))
    out[LINK_ASKER] = hidden("Muda", "system-search", f'"{opener}" link-or-ask %u', "".join(f"x-scheme-handler/{k};" for k in LINKS))
    out |= web_mails(opener)
    # Dolphin looks here before /usr/share. Its own script starts a converter for every document it meets
    out[DATA / "kio_filenamesearch/kio-filenamesearch-grep"] = (HERE / "dolphin-search").read_text()
    return out


def checksum(data):
    return hashlib.sha256(data).hexdigest()


def known():
    return (hooks.read_json(LIST) or {}).get("files", {})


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
        hooks.write(path, data, executable=True)  # KDE runs entries of a home folder only when they may be run
        now[str(path)] = checksum(data)
    hooks.write_json(LIST, {"version": 1, "files": now})
    if now != before:
        tell_the_desktop()


def undo(_ask):
    take_back()
    LIST.unlink(missing_ok=True)
    tell_the_desktop()


if __name__ == "__main__":
    sys.argv[1:] = sys.argv[1:] or ["apply"]
    hooks.run("filetools", apply=apply, undo=undo)
