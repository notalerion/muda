#!/bin/sh
# A group of its own for the user's program: it lives on when the shell ends, and is not counted as its memory
# When memory runs out the program goes before the desktop: as many points as systemd gives to its own (memory-guard)
# Already in one of its own (`muda app`, started by the shell): the same process cannot get a second, its name is taken
grep -qs "/run-p$$-[^/]*\.scope$" /proc/self/cgroup && exec "$@"
{ echo 200 >/proc/self/oom_score_adj; } 2>/dev/null
if systemctl --user show -P Version >/dev/null 2>&1; then
    exec systemd-run --user --scope --quiet --collect --slice=app.slice -- "$@"
fi
exec "$@"
