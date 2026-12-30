#!/usr/bin/env python3
"""Lets the installed shell load its QML by path (why: shell/shell.qml).

    tools/build/local-qml.py PREFIX

Makes lib/qt6/qml-local/qs: the folders of the shell with links to its files, and in each a qmldir, so that
`import qs.services` is an ordinary module for Qt. The shell's own folder stays as it is, for the other way.
Not in lib/qt6/qml: there it would also win over the files of a shell started from the source or in a test.
"""
import os
import re
import shutil
import sys


def main(prefix):
    shell = os.path.join(prefix, "etc/xdg/quickshell/caelestia")
    place = os.path.join(prefix, "lib/qt6/qml-local/qs")
    new = place + ".new"
    shutil.rmtree(new, ignore_errors=True)
    if not os.path.isfile(os.path.join(shell, "start/Main.qml")):
        shutil.rmtree(place, ignore_errors=True)
        return  # a release from before
    for folder, _, files in os.walk(shell):
        inside = os.path.relpath(folder, shell)
        out = os.path.normpath(os.path.join(new, inside))
        # Where it will stand, not where it is made: the same depth
        back = os.path.relpath(folder, out)
        os.makedirs(out)
        types = []
        for name in sorted(files):
            if name != "qmldir":
                os.symlink(os.path.join(back, name), os.path.join(out, name))
            if re.fullmatch(r"[A-Z]\w*\.qml", name):
                with open(os.path.join(folder, name), encoding="utf-8") as file:
                    single = re.search(r"^\s*pragma\s+Singleton\b", file.read(), re.M)
                types.append(f"{'singleton ' if single else ''}{name[:-4]} 1.0 {name}")
        if "qmldir" in files:  # it names the types itself
            with open(os.path.join(folder, "qmldir"), encoding="utf-8") as file:
                types = [line for line in file.read().splitlines() if not line.startswith("module ")]
        if types and inside != ".":
            with open(os.path.join(out, "qmldir"), "w", encoding="utf-8") as file:
                file.write("\n".join(["module qs." + inside.replace(os.sep, "."), *types]) + "\n")
    shutil.rmtree(place, ignore_errors=True)
    os.rename(new, place)


if len(sys.argv) != 2:
    sys.exit(__doc__)
main(sys.argv[1])
