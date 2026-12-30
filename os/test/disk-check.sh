#!/usr/bin/env bash
# Checks os/installer/muda-install on made-up disks in virtual computers. Nothing outside build/iso-disks is written, no
# root, no loop devices, no privileged container. usage: os/test/disk-check.sh [CASE...]   (no case: all, two at a time)
#   refused  bad plans, a disk that changed since the plan, a broken USB in the middle: all as before
#   empty    whole empty disk, locked, asks at the start; a second disk that was not chosen stays byte for byte
#   beside   beside a made-up Windows: every byte outside our part stays, and Windows is in the menu
#   second   system on an NVMe disk, projects and extra memory on the second, both locked, that one opens by itself
#   asks     only the second disk locked
#   advanced lists of steps that are not possible, Windows that is asleep, power lost while a table is written
#   steps    the advanced way, every kind of step in one plan, and the system it makes starts
#   room     Windows made smaller for Muda, all its files the same
#   again    the advanced way fails after its partitions were made: only those go, the next try works; power lost in the middle of that
#   power    the power goes while Windows is made smaller, six times. Damaged files are told, not a failure: ntfsresize cannot prevent them
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")/../.."
work=$PWD/build/iso-disks; mkdir -p "$work"
[ $# -gt 0 ] || set -- refused empty beside second asks advanced steps room again power

in_tools() { nice -n 15 docker run --rm --network "${net:-none}" --memory 5g --cpus 10 --device /dev/kvm -u "$(id -u):$(id -g)" -v "$PWD:/repo:ro" -v "$work:/work" muda-disk-tools "$@"; }

if [ ! -s "$work/root.sfs" ] || [ os/test/disk-Dockerfile -nt "$work/root.sfs" ] || [ os/test/disk-report.sh -nt "$work/root.sfs" ]; then
  nice docker build -q --target root -t muda-disk-root -f os/test/disk-Dockerfile os/test
  nice docker build -q --target tools -t muda-disk-tools -f os/test/disk-Dockerfile os/test
  box=$(docker create muda-disk-root)
  trap 'docker rm -f "$box" >/dev/null' EXIT
  docker cp "$box:/live/vmlinuz" "$work/vmlinuz"; docker cp "$box:/live/initrd" "$work/initrd"
  # With .dockerenv systemd takes itself for a container and does not read the command line of the kernel
  docker export "$box" | nice -n 15 docker run -i --rm --network none -u "$(id -u):$(id -g)" -v "$work:/work" muda-disk-tools \
    bash -c 'rm -f /work/root.sfs; tar --delete .dockerenv | mksquashfs - /work/root.sfs -tar -comp zstd -Xcompression-level 3 -quiet -no-progress && cd /work && sha512sum root.sfs > root.sfs.sha512'
fi
[ -e "$work/windows.ok" ] || in_tools python3 /repo/os/test/disk-run.py windows

bad=0
while [ $# -gt 0 ]; do
  jobs=()
  for case in "${@:1:2}"; do in_tools python3 /repo/os/test/disk-run.py "$case" & jobs+=($!); done
  for job in "${jobs[@]}"; do wait "$job" || bad=1; done
  shift $(($# > 1 ? 2 : 1))
done
exit $bad
