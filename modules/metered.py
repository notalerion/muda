#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
# New: looked at NetworkManager, whose guess this takes, and shell/services/Nmcli.qml, which says the same to the shell
"""Whether the connection of now counts what it loads: `metered.py` ends with 0 when it does, else 1. Without NetworkManager: 1."""
import subprocess
import sys

NM = "org.freedesktop.NetworkManager"
# https://networkmanager.dev/docs/api/latest/nm-dbus-types.html#NMMetered
YES, GUESS_YES, GUESS_NO = "1", "3", "4"
# iPhone, no sign to NetworkManager unlike Android: https://bbs.archlinux.org/viewtopic.php?id=257480
IPHONE = "172.20.10.1"


def said(*command):
    try:
        return subprocess.run(command, capture_output=True, text=True, timeout=5, check=False).stdout.split()
    except (OSError, subprocess.TimeoutExpired):
        return []


def metered():
    answer = said("busctl", "--system", "get-property", NM, "/org/freedesktop/NetworkManager", NM, "Metered")[-1:]
    if answer == [GUESS_NO]:
        return said("ip", "-4", "route", "show", "default")[1:3] == ["via", IPHONE]
    return answer in ([YES], [GUESS_YES])


if __name__ == "__main__":
    sys.exit(not metered())
