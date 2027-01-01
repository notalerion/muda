# SPDX-License-Identifier: GPL-3.0-or-later
# From: bin/muda, its part of this subject

# What our compiled pieces depend on. One line each; an empty value means it does not run.
hyprland_version() { # apart: at login the compositor waits for it, and the other two take twice as long
    echo "hyprland $(Hyprland --version-json 2>/dev/null | sed -n 's/.*"abiHash": *"\([^"]*\)".*/\1/p' || true)"
}

versions() {
    local qs core=''
    hyprland_version
    if qs=$(command -v qs); then
        core=$(LC_ALL=C LANGUAGE= ldd "$qs" 2>/dev/null | sed -n 's/.*libQt6Core[^ ]* => \([^ ]*\).*/\1/p' || true)
        [[ ! $core ]] || core=$(basename "$(realpath "$core" 2>/dev/null || echo "$core")")
    fi
    echo "qt ${core#libQt6Core.so.}"
    echo "quickshell $(qs --version 2>/dev/null | head -n1 || true)"
}

built_for() { cat "$1/build/built-for" 2>/dev/null || true; }

is_ok() { [[ -e $1/build/ok ]]; }

current() { realpath -e "$share/current" 2>/dev/null; }

commit_of() { git -C "$1" rev-parse HEAD; }

name_of() { echo "${1:0:10}-$(sha256sum <<<"$2" | cut -c1-8)"; } # commit versions

# Libraries that went away in a system update
missing_libs() { # release
    [[ -d $1/build/prefix ]] || return 0
    LC_ALL=C LANGUAGE= find "$1/build/prefix" -name '*.so*' -type f -exec ldd {} + 2>/dev/null |
        sed -n 's/^[[:space:]]*\([^ ]*\) => not found.*/\1/p' | sort -u || true
}

lock() {
    mkdir -p "$share"
    exec 9>"$share/lock"
    flock -n 9 || die "another muda is building or updating"
}

activate() { # release [the one that is left: it becomes the oldest, so that a second rollback goes further back]
    local id=${1##*/} left=${2:-}
    [[ ! $left ]] || { mkdir -p "$state" && commit_of "$left" >>"$state/left"; } 2>/dev/null || true
    left=${left##*/}
    ln -sfT "releases/$id" "$share/current" # GNU ln renames a new link over the old one: there is no moment without
    # Oldest first, the current one last
    { [[ ! $left ]] || echo "$left"; grep -vxF -e "$id" ${left:+-e "$left"} "$share/history" 2>/dev/null || true; echo "$id"; } >"$share/history.new"
    mv "$share/history.new" "$share/history"
    WAYLAND_DISPLAY= bash "$1/tools/build/warm-qmlc.sh" "$1" "${XDG_CACHE_HOME:-$HOME/.cache}" 9>&- || true
}

# Commits somebody went back from: they do not come again by themselves, until one is installed by hand or a newer one came
left() { grep -xE '[0-9a-f]{40,64}' "$state/left" 2>/dev/null | sort -u || true; }

earlier() { (tac "$share/history" 2>/dev/null || true) | tail -n +2; }

before() { # release test: the last one used beside it that is whole and passes the test
    local id dir
    while read -r id; do
        dir=$(realpath -e "$releases/$id" 2>/dev/null) || continue
        [[ $dir != "$1" ]] && is_ok "$dir" && "$2" "$dir" || continue
        echo "$dir"
        return
    done < <(tac "$share/history" 2>/dev/null)
    return 1
}

forget_compiled() { # release that goes: only what was compiled of its own files. A link leads to files that stay
    [[ ! -L $1 ]] || return 0
    { find -L "$(realpath "$1")" -type f \( -name '*.qml' -o -name '*.js' -o -name '*.mjs' \) -print0 2>/dev/null || true; } |
        python3 -I "$tree/tools/build/forget-qmlc.py" "${XDG_CACHE_HOME:-$HOME/.cache}/quickshell/qmlcache" || true
}

prune() { # keeps the last ones used, and the one a running session uses. Of a release of the system only the link goes
    local dir id used
    used=$(realpath "$(sed -n 2p "$runtime/muda-session" 2>/dev/null)" 2>/dev/null) || used=''
    for dir in "$releases"/*/; do
        id=$(basename "$dir")
        tail -n "$keep" "$share/history" | grep -qxF "$id" && continue
        [[ $(realpath "$dir") != "$used" ]] || continue
        forget_compiled "${dir%/}"
        rm -rf "${dir%/}"
    done
    replace "$share/history" tail -n "$keep" "$share/history"
}

lay_out() { # repository commit folder: a release in the making, with nothing compiled yet
    rm -rf "$3" # left over from one that did not finish
    mkdir -p "${3%/*}"
    git clone -q --no-checkout "$1" "$3" && git -C "$3" checkout -q --detach "$2"
}

finished() { # release. A power cut must not leave one that is "ok" with empty files
    sync -f "$1"
    touch "$1/build/ok"
    sync "$1/build/ok" "$1/build"
}

# The shell looks for its helpers beside its own folder, as in the source tree
helpers() { # release
    local name
    for name in tools modules hypr themes plugins prototype; do ln -sfn "$1/$name" "$1/build/prefix/etc/xdg/quickshell/$name"; done
}
