# SPDX-License-Identifier: GPL-3.0-or-later
# From: bin/muda, its part of this subject

start_file() { # share folder; in /etc/skel it is the one of whoever gets the file
    local folder="[==[$1]==]"
    [[ $1 != /etc/skel/* ]] || folder='os.getenv("HOME") .. "/.local/share/muda"'
    printf -- '-- muda start file, written by `muda install`. Your settings go in ~/.config/caelestia/hypr-user.lua.\nlocal share = %s\n' "$folder"
    [[ ! -e $1/beside ]] || printf '_G.MUDA_HYPR_DIR = %s\n' "[==[$user/hypr]==]"
    cat <<'LUA'

local quoted = "'" .. share:gsub("'", "'\\''") .. "'"
local function ask()
    local pipe = assert(io.popen("MUDA_SHARE=" .. quoted .. " " .. quoted .. "/current/bin/muda session 2>/dev/null"))
    local release, plugins = pipe:read("l"), pipe:read("l")
    pipe:close()
    return assert(release), plugins
end

local ok, release, plugins = pcall(ask)
if not ok then
    release, plugins = share .. "/current", "no"
end

-- Put a folder first in a path variable, once
local function prepend(name, dir, default)
    local old = os.getenv(name)
    if not old or old == "" then old = default end
    if (":" .. old .. ":"):find(":" .. dir .. ":", 1, true) then return end
    hl.env(name, dir .. ":" .. old)
end

hl.env("MUDA_SHARE", share)
hl.env("MUDA_RELEASE", release)
local own = io.open(share .. "/quickshell/bin/qs")
if own then own:close() end
prepend("PATH", (own and share .. "/quickshell/bin:" or "") .. release .. "/bin", "/usr/local/bin:/usr/bin:/bin")
prepend("XDG_CONFIG_DIRS", release .. "/build/prefix/etc/xdg", "/etc/xdg")

_G.MUDA_PLUGINS = plugins == "yes"
local loaded, err = pcall(dofile, release .. "/hypr/hyprland.lua")

if not loaded then
    local terminal = [[sh -c 'for t in foot kitty alacritty konsole xterm; do command -v $t >/dev/null && exec $t; done']]
    pcall(hl.notification.create, {
        text    = "muda: the desktop did not load. Super+Return: terminal (try `muda doctor` or `muda rollback`). Super+Shift+E: log out.\n" .. tostring(err),
        timeout = 60000,
        icon    = "error",
    })
    pcall(function() hl.bind("SUPER + Return", hl.dsp.exec_cmd(terminal)) end)
    pcall(function() hl.bind("SUPER + SHIFT + E", hl.dsp.exit()) end)
    pcall(function() hl.on("hyprland.start", function() hl.exec_cmd(terminal) end) end)
end
LUA
}

is_ours() { [[ -f $hypr/hyprland.lua ]] && head -n1 "$hypr/hyprland.lua" | grep -q '^-- muda start file'; }

hyprland_runs() { compgen -G "$runtime/hypr/*/.socket.sock" >/dev/null; }

# Shows what has to change outside; does it when $yes is set
outside() {
    local move='' write='' link='' beside_dir=''
    if [[ -e $share/beside ]]; then
        [[ -d $user/hypr/scheme ]] || beside_dir=1
        replace "$share/start.lua" start_file "$share"
        replace "$share/muda.desktop" printf '[Desktop Entry]\nName=Muda\nComment=Muda desktop on Hyprland\nExec=/usr/bin/start-hyprland -- --config "%s"\nType=Application\nDesktopNames=Hyprland\n' \
            "${share//\"/\\\"}/start.lua"
        cmp -s "$share/muda.desktop" "$entry" 2>/dev/null || say "to choose Muda at login, once: sudo install -m644 \"$share/muda.desktop\" $entry"
    elif ! is_ours; then
        write=1
        if [[ -e $hypr || -L $hypr ]] && ! [[ -d $hypr && ! -L $hypr && ( -e $hypr.before-muda || -L $hypr.before-muda ) && ! -e $hypr/hyprland.lua ]]; then
            move=1
        fi
    elif ! cmp -s "$hypr/hyprland.lua" <(start_file "$share") &&
        ! { [[ $share == "$HOME/.local/share/muda" ]] && cmp -s "$hypr/hyprland.lua" <(start_file /etc/skel/.local/share/muda); }; then
        write=1
    fi
    [[ $(readlink "$command_link" 2>/dev/null || true) == "$share/current/bin/muda" ]] || of_muda || link=1 # an installed system has the command

    if [[ $link && ( -e $command_link || -L $command_link ) ]]; then
        say "$command_link exists and is not ours: left alone"
        link=''
    fi
    [[ $beside_dir$move$write$link ]] || return 0
    [[ $yes ]] || say "outside our own folders this would change (do it with --yes):"
    [[ ! $beside_dir ]] || echo "  mkdir  $user/hypr/scheme"
    [[ ! $move ]] || echo "  move   $hypr -> $hypr.before-muda"
    [[ ! $write ]] || echo "  write  $hypr/hyprland.lua"
    [[ ! $link ]] || echo "  link   $command_link -> $share/current/bin/muda"
    [[ $yes ]] || return 0

    [[ ! $beside_dir ]] || mkdir -p "$user/hypr/scheme"
    if [[ $move ]]; then
        [[ ! -e $hypr.before-muda && ! -L $hypr.before-muda ]] || die "$hypr.before-muda already exists; move it away first"
        ! hyprland_runs || die "Hyprland is running and would load the change at once. Log out and run this from a text console (Ctrl+Alt+F3)"
        local stage=$hypr.muda-new.$$
        rm -rf "$stage"
        mkdir -p "$stage/scheme"
        start_file "$share" >"$stage/hyprland.lua"
        mv -T "$hypr" "$hypr.before-muda"
        mv -T "$stage" "$hypr"
        write=''
    fi
    if [[ $write ]]; then
        mkdir -p "$hypr/scheme"
        [[ ! -e $hypr/hyprland.lua ]] || cp "$hypr/hyprland.lua" "$hypr/hyprland.lua.old"
        replace "$hypr/hyprland.lua" start_file "$share"
    fi
    if [[ $link ]]; then
        mkdir -p "$(dirname "$command_link")"
        ln -s "$share/current/bin/muda" "$command_link"
    fi
    say "done"
}

# "name source" of each module that is switched on. Fails when the list cannot be read
enabled_modules() {
    [[ -e $user/modules.json || -L $user/modules.json ]] || return 0
    python3 -I - "$user/modules.json" <<'PY'
import json, sys
try:
    data = json.load(open(sys.argv[1], encoding="utf-8"))
    assert data["format"] == 1, "unknown format"
    lines = [f"{name} {entry['source']}" for name, entry in sorted(data.get("enabled", {}).items())]
except Exception as error:
    sys.exit(f"{type(error).__name__}: {error}")
print("\n".join(lines))
PY
}

# Modules write in the user's files, and only the engine, which is in the release, can undo that
modules_off() {
    local modules name source release folder answer
    modules=$(enabled_modules) || die "cannot read $user/modules.json, so the modules cannot be undone; nothing removed"
    [[ $modules ]] || return 0
    release=$(current) || die "modules are on but no release is active to undo them; nothing removed"
    # First look at all of them, so that a missing one stops this before anything changes
    while read -r name source; do
        folder=$release/modules/$name
        [[ $source != user ]] || folder=$user/modules/$name
        [[ -e $folder/module.json ]] ||
            die "module $name is on but $folder is gone, so it cannot be undone. Bring it back, or clean up by hand and take it out of $user/modules.json; nothing removed"
    done <<<"$modules"
    while read -r name source; do
        echo "  undo   module $name"
        [[ $yes ]] || continue
        answer=$(python3 "$release/shell/profiles/modules_engine.py" disable "$name" --profile "$(cat "$user/profile" 2>/dev/null || true)" </dev/null) ||
            die "module $name could not be undone, nothing removed: $answer"
    done <<<"$modules"
}

programs_as_before() {
    local answer
    [[ -e $state/theme-backup.json ]] || return 0
    echo "  undo   the look of GTK, Qt and KDE programs"
    [[ $yes ]] || return 0
    answer=$(python3 "$tree/themes/apply.py" reset 2>&1) ||
        echo "  left   the look of programs, it could not be undone: $answer. What it was before is in $state/theme-backup.json"
}

uninstall() {
    local name
    [[ ! $yes || ! -d $share ]] || lock
    ! hyprland_runs || [[ ! $yes ]] || die "Hyprland is running. Log out and run this from a text console (Ctrl+Alt+F3)"
    [[ $yes ]] || say "this would change (do it with --yes):"
    if is_ours && [[ -e $hypr.after-muda && ( -e $hypr.before-muda || -L $hypr.before-muda ) ]]; then
        die "$hypr.after-muda already exists; move it away first"
    fi
    modules_off
    programs_as_before
    if is_ours; then
        if [[ -e $hypr.before-muda || -L $hypr.before-muda ]]; then
            echo "  move   $hypr -> $hypr.after-muda"
            echo "  move   $hypr.before-muda -> $hypr"
            [[ ! $yes ]] || { mv -T "$hypr" "$hypr.after-muda"; mv -T "$hypr.before-muda" "$hypr"; }
        else
            echo "  remove $hypr/hyprland.lua"
            [[ ! $yes ]] || rm -f "$hypr/hyprland.lua"
        fi
    elif [[ ! -e $hypr && ! -L $hypr && ( -e $hypr.before-muda || -L $hypr.before-muda ) ]]; then
        echo "  move   $hypr.before-muda -> $hypr"
        [[ ! $yes ]] || mv -T "$hypr.before-muda" "$hypr"
    fi
    if [[ $(readlink "$command_link" 2>/dev/null || true) == "$share/current/bin/muda" ]]; then
        echo "  remove $command_link"
        [[ ! $yes ]] || rm -f "$command_link"
    fi
    if [[ -x $tree/modules/near/menu && $("$tree/modules/near/menu" status 2>/dev/null || true) == on ]]; then
        echo "  remove \"Send to…\" from the menu of the file manager"
        [[ ! $yes ]] || "$tree/modules/near/menu" off >/dev/null || true
    fi
    # By name: other things may live there too, such as private icons
    [[ ! -e $share/beside || ! -e $entry ]] || echo "  left   $entry; remove it with: sudo rm $entry"
    for name in current releases repo src twindesk czkawka history channel lock beside start.lua muda.desktop; do
        [[ -e $share/$name || -L $share/$name ]] || continue
        echo "  remove $share/$name"
        [[ ! $yes ]] || rm -rf "${share:?}/$name"
    done
    if [[ $yes && -d $share ]]; then rmdir "$share" 2>/dev/null || echo "  keep   $share: $(ls -A "$share" | tr '\n' ' ')"; fi
    [[ ! -e $helpers_only ]] || echo "  left   $system; remove it with: sudo rm -r $system"
    echo "  keep   your settings in $user and $config/caelestia"
}
