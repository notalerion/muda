#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Before the sign-in is drawn: takes the wallpaper that each session left (shell/profiles/SignInLook.qml) to where only
root writes and only the sign-in reads. Runs as root from the DisplayCommand of SDDM, installed by login/install.

Any account may write into the first folder. Taken is only a normal file UID.jpg that belongs to UID, has no second name,
begins as a JPEG and is not too large; no link is followed, nothing is waited for, nothing is decoded here.
"""
import grp
import os
import pwd
import os
import re
import shutil
import stat

LEFT = "/run/muda-login"
READY = "/run/muda-sign-in"
LARGEST = 8 << 20
NAME = re.compile(r"([1-9][0-9]{0,9})\.(jpg|face\.jpg)")
JPEG = b"\xff\xd8\xff"
PNG = b"\x89PNG\r\n\x1a\n"


def picture_of(folder: int, name: str, uid: int) -> bytes | None:
    try:
        fd = os.open(name, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK | os.O_CLOEXEC, dir_fd=folder)
    except OSError:
        return None
    with open(fd, "rb") as file:
        about = os.fstat(fd)
        if not stat.S_ISREG(about.st_mode) or about.st_uid != uid or about.st_nlink != 1 or about.st_size > LARGEST:
            return None
        data = file.read(LARGEST + 1)
    return data if (data.startswith(JPEG) or data.startswith(PNG)) and len(data) <= LARGEST else None


def main() -> None:
    reader = grp.getgrnam("sddm").gr_gid
    if os.path.lexists(READY):
        shutil.rmtree(READY)
    os.mkdir(READY, 0o700)
    try:
        folder = os.open(LEFT, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW | os.O_CLOEXEC)
    except OSError:
        return
    seen_faces = set()
    try:
        entries = os.listdir(folder)
    except OSError:
        entries = []
    finally:
        os.close(folder)
    for name in entries:
        found = NAME.fullmatch(name)
        if not found:
            continue
        uid = int(found[1])
        data = picture_of_dir(LEFT, name, uid)
        if data is None:
            continue
        if found[2] == "face.jpg":
            try:
                user_name = pwd.getpwuid(uid).pw_name
            except KeyError:
                continue
            if not re.fullmatch(r"[A-Za-z0-9._-]+", user_name):
                continue
            dest = f"{READY}/face-{user_name}"
            seen_faces.add(user_name)
        else:
            dest = f"{READY}/{uid}.jpg"
        write_ready(dest, data, reader)
    icons_dir = "/var/lib/AccountsService/icons"
    if os.path.isdir(icons_dir):
        for user_name in os.listdir(icons_dir):
            if user_name in seen_faces or not re.fullmatch(r"[A-Za-z0-9._-]+", user_name):
                continue
            path = f"{icons_dir}/{user_name}"
            try:
                fd = os.open(path, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK | os.O_CLOEXEC)
                with open(fd, "rb") as file:
                    about = os.fstat(fd)
                    if not stat.S_ISREG(about.st_mode) or about.st_size > (4 << 20):
                        continue
                    data = file.read((4 << 20) + 1)
            except OSError:
                continue
            if (data.startswith(JPEG) or data.startswith(PNG)) and len(data) <= (4 << 20):
                write_ready(f"{READY}/face-{user_name}", data, reader)
    os.chown(READY, 0, reader)
    os.chmod(READY, 0o750)


def picture_of_dir(base: str, name: str, uid: int) -> bytes | None:
    try:
        folder = os.open(base, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW | os.O_CLOEXEC)
    except OSError:
        return None
    try:
        return picture_of(folder, name, uid)
    finally:
        os.close(folder)


def write_ready(dest: str, data: bytes, reader: int) -> None:
    with open(os.open(dest, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600), "wb") as file:
        file.write(data)
        os.fchown(file.fileno(), 0, reader)
        os.fchmod(file.fileno(), 0o640)


if __name__ == "__main__":
    main()
