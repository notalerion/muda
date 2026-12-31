#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Before the sign-in is drawn: takes the wallpaper that each session left (shell/profiles/SignInLook.qml) to where only
root writes and only the sign-in reads. Runs as root from the DisplayCommand of SDDM, installed by login/install.

Any account may write into the first folder. Taken is only a normal file UID.jpg that belongs to UID, has no second name,
begins as a JPEG and is not too large; no link is followed, nothing is waited for, nothing is decoded here.
"""
import grp
import os
import re
import shutil
import stat

LEFT = "/run/muda-login"
READY = "/run/muda-sign-in"
LARGEST = 8 << 20
NAME = re.compile(r"([1-9][0-9]{0,9})\.jpg")
JPEG = b"\xff\xd8\xff"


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
    return data if data.startswith(JPEG) and len(data) <= LARGEST else None


def main() -> None:
    reader = grp.getgrnam("sddm").gr_gid
    if os.path.lexists(READY):
        shutil.rmtree(READY)
    os.mkdir(READY, 0o700)
    try:
        folder = os.open(LEFT, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW | os.O_CLOEXEC)
    except OSError:
        return
    for name in os.listdir(folder):
        found = NAME.fullmatch(name)
        data = picture_of(folder, name, int(found[1])) if found else None
        if data is None:
            continue
        with open(os.open(f"{READY}/{name}", os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600), "wb") as file:
            file.write(data)
            os.fchown(file.fileno(), 0, reader)
            os.fchmod(file.fileno(), 0o640)
    os.chown(READY, 0, reader)
    os.chmod(READY, 0o750)


if __name__ == "__main__":
    main()
