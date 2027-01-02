#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-or-later
# What the window of a process works on, while it is open (closedWindows.qml): "terminal PID" its folder,
# "files PID" the folder Dolphin shows, as JSON, "program PID" the files it was started with, one on a line
# New: looked at openagain.py, which reads the same; to start Python for each window that is used costs 0.15 s of processor
PULSE="$(dirname "$0")/../../build/plugins/muda-pulse"
case $1 in
terminal|program)
    if [ -x "$PULSE" ]; then
        BLOOD_THREADS=1 exec "$PULSE" work "$1" "$2"
    fi
    ;;
esac

is_shell() {
    child=$1
    stat=$(cat "/proc/$child/stat" 2>/dev/null) || return 1
    # shellcheck disable=SC2086
    set -- ${stat##*) }
    [ "$4" = "$child" ] && [ "$5" != 0 ]
}

case $1 in
terminal)
    here=$(readlink "/proc/$2/cwd")
    for child in $(cat /proc/"$2"/task/*/children 2>/dev/null); do
        ! is_shell "$child" || here=$(readlink "/proc/$child/cwd" || printf '%s' "$here")
    done
    printf '%s\n' "$here"
    ;;
files)
    exec busctl --user --json=short get-property "org.kde.dolphin-$2" /dolphin/Dolphin_1 org.qtproject.Qt.QWidget windowFilePath
    ;;
program)
    cd -P "/proc/$2/cwd" || exit 1
    tr '\0' '\n' <"/proc/$2/cmdline" | tail -n +2 | while IFS= read -r word; do
        case $word in
        -* | *.asar | *.js | *.py | *.jar | *.so) ;;
        *) if [ -f "$word" ]; then realpath -s -- "$word"; fi ;;
        esac
    done
    ;;
esac
