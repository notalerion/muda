# SPDX-License-Identifier: GPL-3.0-or-later
# From: bin/muda, its part of this subject

# Compiled parts (shell/plugin, each of plugins/*) go from release to release for as long as nothing they are made of changes.
# build/parts/NAME: all of that; build/parts/NAME.sum: the files of the part. Written when the part is whole
made_of() { # release part
    local files
    local -a of=("$2" tools/build)
    [[ $2 != shell/plugin ]] || of+=(shell/CMakeLists.txt shell/scripts)
    git -C "$1" rev-parse --verify -q HEAD >/dev/null && git -C "$1" rev-parse "${of[@]/#/HEAD:}" 2>/dev/null || return 1
    built_for "$1"
    g++ --version | head -n1
    files=$(git -C "$1" ls-tree -r --name-only HEAD "$2") || return 1
    [[ ! $'\n'$files$'\n' =~ (/|$'\n')Cargo\.toml$'\n' ]] || rustc --version
}

keep_part() { # release part; its files, a line each, come in
    local at=$1/build/parts/${2//\//_} key
    key=$(made_of "$1" "$2") || return 0
    mkdir -p "${at%/*}"
    (cd "$1" && xargs -r -d '\n' sha256sum --) >"$at.sum" && [[ -s $at.sum ]] && echo "$key" >"$at" || rm -f "$at"
}

# Copies, so the release it comes from can go. True only when each file arrived whole and finds its libraries here
take_part() { # release part
    local name=${2//\//_} key from
    [[ ! $whole ]] && key=$(made_of "$1" "$2") || return 1
    for from in "${1%/*}"/*/ ${parts:+"$parts"/*/} "$1"/build/loaded/*/; do
        from=$(realpath -e "$from" 2>/dev/null) || continue
        [[ $from != "$1" ]] && is_ok "$from" && [[ $(cat "$from/build/parts/$name" 2>/dev/null) == "$key" ]] || continue
        if (
            set -o pipefail
            cd "$from" && cut -c67- "build/parts/$name.sum" | xargs -d '\n' cp -d --preserve=mode,timestamps --reflink=auto --parents -t "$1" -- &&
                cd "$1" && sha256sum --quiet -c "$from/build/parts/$name.sum" &&
                [[ ! $(cut -c67- "$from/build/parts/$name.sum" | LC_ALL=C LANGUAGE= xargs -d '\n' ldd 2>/dev/null | grep 'not found') ]]
        ); then
            mkdir -p "$1/build/parts"
            cp "$from/build/parts/$name"{.sum,} "$1/build/parts/"
            echo "$2 is the one of ${from##*/}"
            return
        fi
        (cd "$1" && cut -c67- "$from/build/parts/$name.sum" | xargs -d '\n' rm -f --) || true
    done
    return 1
}

# docs/parts.txt, a line each: ID VERSION SIZE SHA256 PART. ID is the sum of made_of, so a line fits exactly or not at all.
# os/iso/release parts writes it; it is committed after the build, and is believed as the source is: the tip has to be signed
published_part() { # release part; prints version, size, sum, file
    local key id
    key=$(made_of "$1" "$2") || return 1
    id=$(sha256sum <<<"$key" | cut -c1-16)
    git -C "$share/repo" cat-file blob "$tip:docs/parts.txt" 2>/dev/null |
        awk -v id="$id" -v part="$2" '$1 == id && $5 == part && NF == 5 && !n++ { print $2, $3, $4, "muda-part-" $1 ".tar.zst" } END { exit !n }'
}

# Into a folder that take_part reads like any other release. After the first one that does not come nothing more is asked for
load_part() { # release part; says on 3 why not
    local line version size sum file url why='' into=$1/build/loaded/${2//\//_} packed
    [[ $tip && ! $whole && $EUID != 0 ]] || return 1
    packed=$into.tar.zst
    url=$(git -C "$share/repo" remote get-url origin 2>/dev/null) || url=''
    [[ $url == *://* ]] || url=file://$url
    if ! git -C "$share/repo" cat-file -e "$tip:docs/parts.txt" 2>/dev/null; then
        why="this version has no list of published parts"
    elif ! line=$(published_part "$1" "$2"); then
        echo "$2 was not published for this source and these packages"
        return 1
    elif [[ $(signed "$tip") != yes ]]; then
        why="the list of the published parts is not signed"
    elif read -r version size sum file <<<"$line"
        ! [[ $version =~ ^[0-9]+(\.[0-9]+){2}$ && $size =~ ^[1-9][0-9]{0,9}$ && $size -le $part_most && $sum =~ ^[0-9a-f]{64}$ ]]; then
        why="the line of $2 in the list cannot be read"
    elif ! mkdir -p "$into" || ! curl -fsSL --proto '=https,http,file' --proto-redir '=https' --connect-timeout 20 --speed-limit 1000 --speed-time 30 \
        --max-filesize "$size" -o "$packed" "${url%.git}/releases/download/v$version/$file"; then
        why="$2 could not be loaded"
    elif [[ $(stat -c %s "$packed") != "$size" || $(sha256sum <"$packed" | cut -d ' ' -f 1) != "$sum" ]]; then
        why="$2 is not the one that was published"
    elif ! (set -o pipefail; zstd -dcq "$packed" | python3 -I "$tree/tools/unpack-part.py" "$into" "$2") || ! touch "$into/build/ok"; then
        why="$2 could not be unpacked"
    fi
    rm -f "$packed"
    [[ $why ]] || return 0
    tip=''
    rm -rf "$into"
    say "compiling here, nothing more is taken ready made: $why" >&3
    return 1
}

ready_part() { # release part
    ! take_part "$@" || return 0
    load_part "$@" || return 1
    take_part "$@" || { say "compiling $2 here: the published one does not fit this computer" >&3; return 1; }
}

within_memory() { # command, on as many processors as there are free GB
    local processors
    processors=$(python3 -c 'import os, re
free = int(re.search(r"MemAvailable:\s+(\d+)", open("/proc/meminfo").read())[1]) // 1_000_000
print(*sorted(os.sched_getaffinity(0))[:max(1, free)], sep=",")') || return 1
    nice taskset -c "$processors" "$@"
}

strip_libs() { find "$1/build/prefix" -name '*.so*' -type f -exec strip -g {} + || true; } # release

# Everything of a release that is compiled. Says on 3 what it goes on without
compile() { # release
    local plugin part mark=$1/build/part.mark
    local -a make
    if ! grep -q -- '--qml)' "$1/tools/build/build.sh"; then # a release from before
        within_memory "$1/tools/build/build.sh" || return 1
        strip_libs "$1"
    elif ready_part "$1" shell/plugin; then
        within_memory "$1/tools/build/build.sh" --qml || return 1
    else
        within_memory "$1/tools/build/build.sh" --shell || return 1
        strip_libs "$1"
        (cd "$1" && find build/prefix \( -path build/prefix/etc -o -path build/prefix/lib/qt6/qml-local \) -prune -o ! -type d -print) |
            keep_part "$1" shell/plugin
    fi
    for plugin in "$1"/plugins/*/; do
        part=plugins/$(basename "$plugin")
        ! ready_part "$1" "$part" || continue
        if [[ -e $plugin/build.sh ]]; then make=(bash "$plugin/build.sh"); else make=(make -C "$plugin"); fi
        touch "$mark"
        if within_memory "${make[@]}"; then
            (cd "$1" && find build/plugins "$part" -type f -newer "$mark") | keep_part "$1" "$part"
        elif [[ $part == plugins/muda-core ]]; then
            return 1 # the shell needs it
        else
            say "optional plugin ${part#*/} does not build here, going on without it" >&3
        fi
    done
    rm -rf "$1/build/obj" "$1/build/tmp" "$1/build/loaded" "$mark"
    helpers "$1"
}
