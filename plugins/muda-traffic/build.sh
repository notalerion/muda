#!/usr/bin/env bash
set -euo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
root=$(cd "$here/../.." && pwd)
mkdir -p "$root/build/plugins" "$root/build/src" "$root/build/obj"

find_blood() {
    local cand
    for cand in /usr/lib/muda/blood/blood /usr/local/lib/muda/blood "${HOME:-/nonexistent}/.blood/bin/blood"; do
        if [[ -x $cand ]]; then
            echo "$cand"
            return
        fi
    done
    if command -v blood >/dev/null 2>&1; then
        command -v blood
        return
    fi
    local ver=0.0.28 sum=6722f48ec0407017595c0539682077132385607710f1657e3766884a6483365b
    local dir=$root/build/src/blood-$ver
    if [[ -x $dir/blood ]]; then
        echo "$dir/blood"
        return
    fi
    [[ $(uname -sm) == "Linux x86_64" ]] || return 1
    local tmp
    tmp=$(mktemp -d "$root/build/src/.blood.XXXXXX")
    trap 'rm -rf "$tmp"' RETURN
    local url=https://github.com/anomalyco/blood/releases/download/v$ver/blood-$ver-linux-x86_64.tar.gz
    curl -fsSL "$url" -o "$tmp/blood.tar.gz"
    echo "$sum  $tmp/blood.tar.gz" | sha256sum -c --quiet
    mkdir -p "$tmp/out"
    tar -xzf "$tmp/blood.tar.gz" -C "$tmp/out"
    [[ -x $tmp/out/blood && -s $tmp/out/std-store/sysroot.k2 ]]
    rm -rf "$dir"
    mv "$tmp/out" "$dir"
    echo "$dir/blood"
}

blood_bin=$(find_blood)
db=$root/build/obj/muda-traffic-db
export BLOOD_CPU=${BLOOD_CPU:-${MUDA_BUILD_CACHE:+generic}}
export BLOOD_CPU=${BLOOD_CPU:-native}
lto=()
! command -v ld.lld >/dev/null 2>&1 || lto=(--lto thin)
cd "$here"
"$blood_bin" --db "$db" build muda_traffic.main --release --opt 3 "${lto[@]}" -o "$root/build/plugins/.muda-traffic.$$"
mv -f "$root/build/plugins/.muda-traffic.$$" "$root/build/plugins/muda-traffic"
