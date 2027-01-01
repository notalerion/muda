# SPDX-License-Identifier: GPL-3.0-or-later
"""A program of the system that reads a file of a stranger sees that file and nothing else"""
import os
import subprocess

# As PDF_CAGE of plugins/muda-find/src/inside.rs: the programs of the system and one file, no folder of the user, no network
WALLS = ("timeout", "-k", "1", "30", "prlimit", f"--as={1 << 30}", "--cpu=20", "--core=0", "bwrap",
         "--unshare-user", "--unshare-all", "--disable-userns", "--die-with-parent", "--new-session", "--clearenv", "--setenv", "VIPS_CONCURRENCY", "1",
         "--ro-bind", "/usr", "/usr", "--symlink", "usr/bin", "/bin", "--symlink", "usr/lib", "/lib", "--symlink", "usr/lib", "/lib64", "--proc", "/proc", "--dev", "/dev", "--tmpfs", "/tmp")


def said_of(file, *command, most, folders=()):
    """What it says of a file, nothing when it says more than `most`. It reads an open file as /dev/stdin, a path as /in; `folders` it sees too"""
    by_name = isinstance(file, (str, os.PathLike))
    seen = [word for folder in folders for word in ("--ro-bind-try", folder, folder)] + (["--ro-bind", str(file), "/in"] if by_name else [])
    with subprocess.Popen([*WALLS, *seen, "--", *command], stdin=subprocess.DEVNULL if by_name else file, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL) as process:
        said = process.stdout.read(most + 1)
        process.terminate()
    return said if len(said) <= most else b""
