#!/usr/bin/env bash
# Build the shell and its missing dependencies into build/, without root.
#
#   tools/build/build.sh             shared tree -> build/prefix
#   tools/build/build.sh --ref REF   committed version -> build/prefix-ref
#   tools/build/build.sh --shell     without plugins/muda-core, which bin/muda builds with the other plugins
#   tools/build/build.sh --qml       only what is not compiled; the libraries are in build/prefix already
#
# Versions before the CAELESTIA_AUDIO_ANALYSIS option (such as ff46702) need aubio
# and libcava, or stand-ins for them, visible to pkg-config. They also need
# CPLUS_INCLUDE_PATH=build/prefix-ref/include (absolute), because Caelestia.State
# did not link the library whose headers it includes.
#
# Extra CMake arguments for the shell go after `--`:
#   tools/build/build.sh -- -DCAELESTIA_AUDIO_ANALYSIS=ON
set -euo pipefail

root=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
# Compiled code is one for all. From the copy of an agent it would take away the installed shell and then fail
[[ ! -L $root/build ]] || { echo "build.sh: this is a copy. tools/tree give, then $(dirname "$(realpath "$root/build")")/tools/build/build.sh" >&2; exit 2; }
src=$root/build/src
name=tree ref= part=all

while (($#)); do
    case $1 in
        --ref) ref=${2:?--ref needs a commit}; name=ref; shift 2 ;;
        --shell) part=shell; shift ;;
        --qml) part=qml; shift ;;
        --) shift; break ;;
        *) echo "usage: build.sh [--ref REF | --shell | --qml] [-- CMAKE_ARGS...]" >&2; exit 2 ;;
    esac
done

# Said now and not after minutes of building
[[ $ref || $part != all ]] || command -v cargo >/dev/null || { echo "build.sh: cargo is missing, the helpers of the shell need it (package rust)" >&2; exit 1; }

mkdir -p "$root/build/obj/$name"
exec 8>"$root/build/obj/$name/lock"
flock 8
commit=$(git -C "$root" rev-parse HEAD)

prefix=$root/build/prefix
[[ $name == tree ]] || prefix+=-$name
obj=$root/build/obj/$name

# Keep compiler temporaries inside build/ too
export TMPDIR=$root/build/tmp
mkdir -p "$src" "$obj" "$TMPDIR"

# Pins come from shell/flake.lock
fetch() { # dir url commit
    local dir=$src/$1
    [[ $(git -C "$dir" rev-parse --verify -q HEAD 2>/dev/null) == "$3" && -d $dir/.git ]] && return
    git init -q "$dir"
    git -C "$dir" fetch -q --depth 1 "$2" "$3"
    git -C "$dir" checkout -q --detach "$3"
}

runpath_to_lib='$ORIGIN/../..;$ORIGIN/../../..;$ORIGIN/../../../..'

build() { # source-dir name cmake-args...
    local from=$1 out=$obj/$2
    shift 2
    cmake -S "$from" -B "$out" -G Ninja \
        -DCMAKE_BUILD_TYPE=Release \
        -DCMAKE_C_FLAGS_RELEASE="-O2 -DNDEBUG" \
        -DCMAKE_CXX_FLAGS_RELEASE="-O2 -DNDEBUG" \
        -DCMAKE_INTERPROCEDURAL_OPTIMIZATION_RELEASE=ON \
        -DCMAKE_INSTALL_PREFIX="$prefix" \
        -DCMAKE_INSTALL_LIBDIR=lib \
        -DCMAKE_INSTALL_RPATH="$runpath_to_lib" \
        -DINSTALL_QMLDIR=lib/qt6/qml \
        -DDISTRIBUTOR=muda \
        "$@"
    cmake --build "$out" -- -k 0 # report every error at once
    cmake --install "$out" >"$out/install.log"
}

lib_rev=4b30efa6a40e8e3268d3980a992ffa9aae1a880e
shapes_rev=32ad9ce328bb77ed349b40a3be10ee9ea610b8ab
if [[ $part != qml ]]; then
    fetch caelestia-lib https://github.com/caelestia-dots/lib "$lib_rev"
    fetch m3colours https://github.com/soramanew/m3colours f38b9185357d22bd1b63e7dd14c0c044c268c4cd
    fetch m3shapes https://github.com/soramanew/m3shapes "$shapes_rev"

    # INSTALL_SUDOERS writes to /etc/sudoers.d by default
    build "$src/caelestia-lib" caelestia-lib \
        -DVERSION=0.0.1 -DGIT_REVISION="$lib_rev" \
        -DINSTALL_SUDOERS=OFF -DINSTALL_POLKIT=OFF \
        -DFETCHCONTENT_FULLY_DISCONNECTED=ON \
        -DFETCHCONTENT_SOURCE_DIR_M3COLOURS="$src/m3colours" &
    lib_pid=$!
    build "$src/m3shapes" m3shapes
    wait "$lib_pid"
fi

shell_src=$root/shell
if [[ $ref ]]; then
    shell_src=$src/shell-ref
    rm -rf "$shell_src"
    mkdir "$shell_src"
    # Archiving the commit keeps its date on the files, so rebuilds stay incremental
    git -C "$root" archive "$ref" shell | tar -x --strip-components=1 -C "$shell_src"
fi

# Files deleted from the source must not survive in the prefix
rm -rf "$prefix/etc/xdg/quickshell/caelestia"
[[ $part != qml ]] || set -- -DENABLE_MODULES=shell "$@"
build "$shell_src" shell \
    -DVERSION=2.7.0 -DGIT_REVISION="$(git -C "$root" rev-parse "${ref:-HEAD}")" \
    -DCMAKE_PREFIX_PATH="$prefix" \
    -DCAELESTIA_AUDIO_ANALYSIS=OFF \
    "$@"

if [[ ! $ref ]]; then
    [[ $part != all ]] || bash "$root/plugins/muda-core/build.sh"
    python3 "$root/tools/build/local-qml.py" "$prefix"
    bash "$root/tools/build/warm-qmlc.sh" "$root" "$root/build/run/cache" || true
    [[ $part == qml ]] || echo "$commit" >"$obj/built"
fi

echo "Installed in $prefix"
