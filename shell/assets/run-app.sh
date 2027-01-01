#!/bin/sh
# A group of its own for the user's program: it lives on when the shell ends, and is not counted as its memory
# When memory runs out the program goes before the desktop: as many points as systemd gives to its own (memory-guard)
# Already in one of its own (`muda app`, started by the shell): the same process cannot get a second, its name is taken
grep -qs "/app-muda-[^/]*-[0-9]*a$$\.scope$" /proc/self/cgroup && exec "$@"
{ echo 200 >/proc/self/oom_score_adj; } 2>/dev/null
program=$1
case $1 in
    */run-role.sh) for word in "$@"; do case $word in "$1" | --) ;; *) program=$word; break ;; esac; done ;;
esac
program=${program##*/}
case $program in *[!A-Za-z0-9_.-]* | ????????????????????????????????????????*) program=$(printf %.40s "$program" | tr -c A-Za-z0-9_.- _) ;; esac
read -r up _ </proc/uptime
if systemctl --user show -P Version >/dev/null 2>&1; then
    exec systemd-run --user --scope --quiet --collect --slice=app.slice --unit="app-muda-$program-${up%.*}${up#*.}a$$" -- "$@"
fi
exec "$@"
