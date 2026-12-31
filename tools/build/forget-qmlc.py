#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""find RELEASE -print0 | forget-qmlc.py CACHE: takes away what Qt compiled of exactly these files.
Qt names it by the path: https://github.com/qt/qtdeclarative/blob/v6.12.0/src/qml/common/qv4compileddata.cpp (cacheFilePath)
New: looked at warm-qmlc.sh, which makes them; Qt never takes one away."""
import hashlib
import os
import sys


def compiled_name(path):
    return f"{hashlib.sha1(path).hexdigest()}.{os.fsdecode(os.path.basename(path)).split('.', 1)[1]}c"


def main():
    cache = sys.argv[1]
    for path in filter(None, sys.stdin.buffer.read().split(b"\0")):
        try:
            os.unlink(os.path.join(cache, compiled_name(path)))
        except FileNotFoundError:
            pass


main()
