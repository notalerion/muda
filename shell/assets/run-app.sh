#!/bin/sh
# A group of its own for the user's program: it lives on when the shell ends, and is not counted as its memory
# When memory runs out the program goes before the desktop: as many points as systemd gives to its own (memory-guard)
{ echo 200 >/proc/self/oom_score_adj; } 2>/dev/null
if systemctl --user show -P Version >/dev/null 2>&1; then
    exec systemd-run --user --scope --quiet --collect --slice=app.slice -- "$@"
fi
exec "$@"
