# SPDX-License-Identifier: GPL-3.0-or-later
# From: bin/muda, its part of this subject

# What this computer lacks to build and check, a line each
lacking() {
    local name package
    for name in git cmake ninja make g++ pkg-config; do
        command -v "$name" >/dev/null || echo "  MISSING  $name: building"
    done
    command -v cargo >/dev/null || echo "  MISSING  cargo: building. On Arch: sudo pacman -S rust"
    while read -r name package; do
        [[ -d /usr/lib/cmake/$name ]] || pkg-config --exists "$name" 2>/dev/null || echo "  MISSING  $name: building. On Arch: sudo pacman -S $package"
    done <<'LIST'
libpipewire-0.3 libpipewire
libqalculate libqalculate
hyprland hyprland
Qt6Multimedia qt6-multimedia
Qt6ShaderTools qt6-shadertools
LIST
    name=$(qs --version 2>/dev/null | head -n1 || true)
    [[ $name == Quickshell\ * ]] || echo "  MISSING  quickshell: this is ${name:-not there}; Muda needs the original. On Arch: sudo pacman -S quickshell, or one only for Muda: docs/LTS.md"
    ! of_muda || return 0 # see build()
    for name in bwrap jq dbus-run-session hyprctl; do
        command -v "$name" >/dev/null || echo "  MISSING  $name: the sandbox checks before an update"
    done
    command -v kwin_wayland >/dev/null || echo "  MISSING  kwin_wayland: the sandbox checks before an update. On Arch: sudo pacman -S kwin"
    if ! grep -qs '^vgem ' /proc/modules; then
        echo "  MISSING  vgem: the checks must not touch the real graphics card. As root, once:"
        echo "           echo vgem > /etc/modules-load.d/vgem.conf && modprobe vgem"
    fi
}

# Builds and checks a commit in its own folder; sets `built`. Does not touch `current`.
build() { # commit
    local commit=$1 now dir free log source=$share/repo
    log=$(lacking)
    [[ ! $log ]] || die "these are needed first, nothing changed:"$'\n'"$log"
    now=$(versions)
    dir=$releases/$(name_of "$commit" "$now$whole")
    built=$dir
    if is_ok "$dir"; then
        say "already built: ${dir##*/}"
        return
    fi
    free=$(df --output=avail -BG "$share" | tail -n1 | tr -dc 0-9)
    ((free >= need_gb)) || die "building needs $need_gb GB free, there are $free"

    # Of a history that is gone from there, the release itself still has it
    git -C "$source" cat-file -e "$commit^{commit}" 2>/dev/null || source=$(current)
    lay_out "$source" "$commit" "$dir"
    mkdir -p "$dir/build" "$share"/{src,twindesk}
    ln -s "$share/src" "$dir/build/src" # downloads are shared, so a rebuild works offline
    ln -s "$share/twindesk" "$dir/build/twindesk" # built once for all releases, see twindesk()
    echo "$now" >"$dir/build/built-for"

    # The sandbox needs vgem, which an installed system does not load for this alone. There a release that does not start is
    # replaced at login: safe mode, then the one before it
    local sandbox=1
    ! of_muda || sandbox=''
    # Minutes of building are for nothing when the checks after it cannot run
    if [[ $sandbox && -e $dir/tools/nested/session ]] && ! "$dir/tools/nested/session" true >"$dir/build/sandbox.log" 2>&1 9>&-; then
        tail -n 3 "$dir/build/sandbox.log" >&2
        die "the sandbox for the checks does not run here, nothing changed"
    fi

    log=$dir/build/build.log
    say "building ${dir##*/}; log: $log"
    compile "$dir" 3>&1 >"$log" 2>&1 9>&- || {
        tail -n 20 "$log" >&2
        rm -rf "$dir/build/obj" "$dir/build/loaded" # some GB; the log stays
        die "the build failed, nothing changed; log: $log"
    }
    if [[ $sandbox ]]; then
        say "checking it in the sandbox"
        "$dir/tools/check-all" --release 9>&- || die "the checks failed, nothing changed"
    fi
    finished "$dir"
}

# The tree this file is in, as committed, built for all users of a system that is being made. No sandbox runs there.
# MUDA_BUILD_CACHE: a folder for downloads and for what cargo compiled
build_system() { # folder; an absolute path, the libraries know it
    local base=$1 now dir plugin cache=${MUDA_BUILD_CACHE:-}
    now=$(versions)
    ! grep -q ' $' <<<"$now" || die "one of these does not run here:"$'\n'"$now"
    dir=$base/releases/$(name_of "$(commit_of "$tree")" "$now")
    if ! is_ok "$dir"; then
        lay_out "$tree" "$(commit_of "$tree")" "$dir"
        git -C "$dir" remote set-url origin "$(git -C "$tree" remote get-url origin)"
        mkdir -p "$dir/build/obj"
        echo "$now" >"$dir/build/built-for"
        if [[ $cache ]]; then
            mkdir -p "$cache/src"
            ln -s "$cache/src" "$dir/build/src"
            for plugin in "$dir"/plugins/*/Cargo.toml; do
                plugin=$(basename "${plugin%/*}")
                mkdir -p "$cache/cargo/$plugin"
                ln -s "$cache/cargo/$plugin" "$dir/build/obj/$plugin"
            done
        fi
        compile "$dir" 3>&2 || die "the build failed"
        rm -rf "$dir/build/src" "$dir/build/run"
        finished "$dir"
    fi
    ln -sfT "releases/${dir##*/}" "$base/current"
    find "$base/releases" -mindepth 1 -maxdepth 1 ! -name "${dir##*/}" -exec rm -rf {} +
}
