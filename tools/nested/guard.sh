# Source this first in anything that must only run inside tools/nested/session.
# It exits 3 unless all of these hold; no environment variable can talk it round:
#   1. /run/muda-nested exists. /run belongs to root, and only `session` replaces it.
#   2. This is not the system's first PID namespace, whose number is fixed in the kernel,
#      and /proc is the one of this namespace.
#   3. XDG_RUNTIME_DIR is the sandbox's own.
_ns=$(/usr/bin/readlink /proc/self/ns/pid)
if [[ ! -e /run/muda-nested || -z $_ns || $_ns == 'pid:[4026531836]' ||
    $(/usr/bin/readlink /proc/1/ns/pid) != "$_ns" ||
    ${XDG_RUNTIME_DIR:-} != /run/nested ]]; then
    echo "$0: refusing: not inside tools/nested/session" >&2
    exit 3
fi
unset _ns
