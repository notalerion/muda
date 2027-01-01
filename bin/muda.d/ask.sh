# SPDX-License-Identifier: GPL-3.0-or-later
# From: bin/muda, its part of this subject

to_shell() {
    local pid
    pid=$(cat "$runtime/muda-shell.up" 2>/dev/null) || die "the shell is not running"
    timeout 15 qs ipc --pid "$pid" call "$@" 2>/dev/null || die "the shell does not answer"
}

near() { # FILES: the window of the running shell
    local files
    files=$(python3 -I -c 'import json, os, sys; print(json.dumps([os.path.abspath(f) for f in sys.argv[1:]]))' "$@")
    # "files:" because qs takes an argument that starts with [ apart
    to_shell near send "files:$files"
}

# Built when the user asks for it. An installed release keeps it beside the releases, so that an
# update does not download it again; build() links to it
twindesk() {
    local script=$tree/modules/twindesk/build
    if [[ $tree == */releases/* ]]; then
        export MUDA_TWINDESK_BUILD=$share/twindesk
        export MUDA_TWINDESK_DIR=$share/twindesk/current
    fi
    case ${1:-} in
        build) nice "$script" ;;
        remove)
            python3 -I "$tree/modules/twindesk/twindesk.py" status | grep -q '"running": false' ||
                die "TwinDesk is running; switch Shared desk off first"
            "$script" --remove
            ;;
        *) die "twindesk build or remove" ;;
    esac
}

# A program for the keys of Hyprland, also while the shell is in trouble
app() { # terminal|audio|explorer|browser|editor|root-copy (the terminal with that command)
    local id='' ask='' set=$config/caelestia/shell.json run=$tree/shell/assets/run-app.sh # a group of its own
    local -a chosen=() others=()
    case ${1:-} in
        browser) id=$(xdg-settings get default-web-browser 2>/dev/null) || true ;;
        editor) id=$(xdg-mime query default text/plain 2>/dev/null) || true ;;
        explorer) exec "$run" "$tree/modules/files/open" ;;
        terminal | audio | root-copy)
            [[ $1 != root-copy ]] || ask='"$1" root-copy; read -rp "Enter closes this window. "'
            set -- "${1/root-copy/terminal}"
            mapfile -t chosen < <(jq -r --arg k "$1" '.general.apps[$k] // [] | .[]' "$set" 2>/dev/null)
            mapfile -t others < <(jq -r --arg k "$1" '.roles[] | select(.kind == $k) | .programs[].run // empty' "$tree/shell/assets/programs.json" 2>/dev/null)
            exec "$run" "$tree/shell/assets/run-role.sh" "${chosen[@]}" -- "${others[@]}" -- ${ask:+-e bash -c "$ask" muda "$tree/bin/muda"} ;;
        *) die "app terminal, audio, explorer, browser or editor" ;;
    esac
    [[ $id ]] || die "no $1 is chosen; choose one in Settings > Apps > Default apps"
    command -v gtk-launch >/dev/null || die "gtk-launch is missing (install gtk3)"
    exec "$run" gtk-launch "${id%.desktop}"
}

# Keep awake. The state lives in the shell; this asks it
awake() {
    local minutes what=${1:-status} answer
    local bad="awake on, off, status, 90m, 2h, until 18:30, while PROGRAM, screen on|off, lid on|off"
    case $what in
        on) to_shell idleInhibitor enable ;;
        off) to_shell idleInhibitor disable ;;
        status) ;;
        until) [[ $(to_shell idleInhibitor until "${2:-}") == true ]] || die "a time looks like 18:30" ;;
        while) [[ $(to_shell idleInhibitor program "${2:-}") == true ]] || die "one name of a program, as ps shows it" ;;
        screen | lid)
            [[ ${2:-} == on || ${2:-} == off ]] || die "$bad"
            to_shell idleInhibitor set "$what" "$([[ $2 == on ]] && echo true || echo false)" >/dev/null
            ;;
        *)
            [[ $what =~ ^([1-9][0-9]{0,3})([mh])$ ]] || die "$bad"
            minutes=${BASH_REMATCH[1]}
            [[ ${BASH_REMATCH[2]} == m ]] || minutes=$((minutes * 60))
            to_shell idleInhibitor minutes "$minutes"
            ;;
    esac
    # The list of programs is looked through in the background
    [[ $what != while ]] || sleep 0.5
    answer=$(to_shell idleInhibitor status)
    jq -r 'if .awake then "awake" + (if .program != "" and .minutes < 0 then ", while \(.program) runs" elif .minutes >= 0 then ", \(.minutes) min left" else ", until switched off" end)
        + (if .screen then ", screen on" else ", the screen may go dark" end)
        + (if .lid then ", lid closed too" else "" end)
        elif .low then "off: the battery is at the level where it ends (\(.floor)%)" else "off" end' <<<"$answer"
    [[ $what =~ ^(off|status|while|screen|lid)$ ]] || jq -e .awake <<<"$answer" >/dev/null
}
