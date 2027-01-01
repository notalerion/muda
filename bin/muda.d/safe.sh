# SPDX-License-Identifier: GPL-3.0-or-later
# From: bin/muda, its part of this subject

# $state/starting names the release while it starts; it goes after 20 s on the screen
# (settle), and an end in order too, whenever it comes, unless no shell lives by then (ended). Still there at the next login: that start failed. The first time
# $state/missed gets the release and everything is tried once more (the power may have gone), the second time in a row it goes with less.
# A release that never worked gets no such second try when there is one before it that did.
# $state/safe: level, release, reason. It stays until `muda shell retry`, another release or the try below.
# $state/again: the release that held for 20 s with less; the next login tries everything, once: it becomes $state/tried,
# and there is no second try until a session with everything has ended in order, or `muda shell retry`.
# What failed before a cut-off update was mended ($mended is newer) does not count any more. Once for each mending:
# $state/mended has the time of the last one seen, for a clock that was ahead would make it newer for ever.
#   1 no compositor plugins, no modules or styles of the user's own
#   2 the default style without modules
#   3 only a bar with a way out (shell/rescue)

safe_level() { # release
    local level='' release=''
    { read -r level; read -r release; } 2>/dev/null <"$state/safe" || true
    if [[ $release == "$1" && $level == [123] ]]; then echo "$level"; else echo 0; fi
}

safer() { # release reason: one step
    local level
    level=$(safe_level "$1")
    mkdir -p "$state"
    printf '%s\n' "$((level < 3 ? level + 1 : 3))" "$1" "$2" >"$state/safe"
}

names() { [[ $(cat "$state/$1" 2>/dev/null) == "$2" ]]; } # file release

young() { # file
    local now made
    printf -v now '%(%s)T' -1
    made=$(stat -c %Y "$1" 2>/dev/null) || made=$now
    ((now - made < 25))
}

# start_shell and run_shell take the file of a shell away that died. An older mark without one means that there is no
# desktop: whoever sits before a black screen presses the power button, in order.
# systemd ends the programs started here too, https://www.freedesktop.org/software/systemd/man/latest/systemd.kill.html#SendSIGHUP=
ended() {
    local release='' mark=$state/starting
    { read -r _; read -r release; } 2>/dev/null <"$runtime/muda-session" || return 0
    if [[ -e $mark ]]; then
        if [[ $runtime/muda-shell.pid -nt $mark || $runtime/muda-shell.up -nt $mark ]] || young "$mark"; then
            : >"$mark"
            rm -f "$mark" || true
        fi
    elif [[ $(safe_level "$release") == 0 ]]; then
        rm -f "$state/tried"
    fi
}

# Releases that once ran for 20 seconds with everything
worked() { grep -qsxF "${1##*/}" "$state/good"; }

# Leaves a release that never worked for the last one that did, without a question. Prints it
go_back() { # release
    local to
    to=$(before "$1" worked) && activate "$to" "$1" >/dev/null || return 1
    echo "${1##*/}" >"$runtime/muda-back" # for tell_safe
    echo "$to"
}

# Whether this Hyprland has the plugins, from now on
plugins_now() { # yes|no
    local pin=$runtime/muda-session
    [[ -r $pin && $(tail -n 1 "$pin") != "$1" ]] || return 0
    replace "$pin" printf '%s\n' "$(head -n 2 "$pin")" "$1" || true
    hyprctl reload >/dev/null 2>&1 || true
}

# A message with buttons. The shell shows it, and needs a moment before it can
note() { # title text KEY=LABEL...
    local title=$1 text=$2 button
    local -a buttons=()
    if ! command -v notify-send >/dev/null; then tell 0 "$title. $text"; return; fi
    for button in "${@:3}"; do buttons+=(-A "$button"); done
    # The one before still waits for its answer when the shell that showed it ended
    [[ ! -s $runtime/muda-note.pid ]] || pkill -s "$(<"$runtime/muda-note.pid")" || true
    # shellcheck disable=SC2016
    setsid bash -c 'echo $$ >"$XDG_RUNTIME_DIR/muda-note.pid"
        gdbus wait --session --timeout 20 org.freedesktop.Notifications
        timeout 1h notify-send -e -p -t 120000 -a Muda -i dialog-warning -u critical "${@:3}" | {
            read -r id; echo "$id" >"$2"
            read -r answer
            case $answer in
                retry) exec "$1" shell retry ;;
                back) "$1" rollback && hyprctl dispatch "hl.dsp.exit()" ;;
                restart) hyprctl dispatch "hl.dsp.exit()" ;;
            esac
        }' _ "$tree/bin/muda" "$runtime/muda-safe.note" "${buttons[@]}" -- "$title" "$text" >/dev/null 2>&1 </dev/null &
}

# What the user has to know about this start, in one message
tell_safe() { # level
    local title='' text='' crashed=$runtime/muda-crashed back=$runtime/muda-back
    local -a buttons=()
    if [[ -e $back ]]; then
        title="The new version of Muda did not work" text="You have the one before it again. "
    elif [[ -e $crashed ]]; then
        title="The desktop had to start again" text="The programs that were open are closed. Some extras, such as the buttons in title bars, are off until you sign in again. "
        buttons=("restart=Restart the desktop")
        [[ $(wc -l 2>/dev/null <"$share/history") -lt 2 ]] || buttons+=("back=Go back to the version before")
    fi
    rm -f "$back" "$crashed"
    case $1 in
        1) text+="Your own modules and styles are off, and what is added to windows" ;;
        2) text+="It runs with the default style and without modules" ;;
        3) return 0 ;; # that bar says it itself
    esac
    if [[ $1 != 0 ]]; then
        [[ $title ]] || title="Safe mode"
        text+=": $(tail -n 1 "$state/safe")."
        buttons=("retry=Try again with everything" "${buttons[@]:1}")
    fi
    [[ ! $title ]] || note "$title" "${text% }" "${buttons[@]}"
}

# First line: the release. Second: yes when its compositor plugins fit this Hyprland.
# The answer stays the same for as long as this Hyprland runs, whatever is updated meanwhile.
session() {
    local id=${HYPRLAND_INSTANCE_SIGNATURE:-} pin=$runtime/muda-session release fits=no crashes=0 back
    if [[ $id && -r $pin && $(head -n1 "$pin") == "$id" ]]; then
        tail -n 2 "$pin"
        return
    fi
    release=$(current) || die "nothing is installed"
    if [[ $id ]]; then
        # Hyprland ended by itself (os/system/usr/local/lib/muda/hyprland): the first time without its plugins, then with less
        crashes=$(cat "$runtime/muda-crashed" 2>/dev/null) || crashes=0
        if ((crashes == 0)) && [[ -e $mended ]] && [[ $mended -nt $state/mended || $state/mended -nt $mended ]] &&
            mkdir -p "$state" && touch -r "$mended" "$state/mended" 2>/dev/null &&
            [[ $mended -nt $state/starting && $mended -nt $state/safe ]]; then
            rm -f "$state"/{starting,safe,again,missed} || true
        fi
        if ((crashes == 0)) && names starting "$release" && [[ $(safe_level "$release") == 0 ]] &&
            ! names tried "$release" && ! names missed "$release" &&
            { worked "$release" || ! before "$release" worked >/dev/null; } && echo "$release" 2>/dev/null >"$state/missed"; then
            :
        elif names starting "$release" || ((crashes > 1)); then
            if [[ $(safe_level "$release") != 0 ]] && ! worked "$release" && back=$(go_back "$release"); then
                release=$back
            elif ((crashes)); then
                safer "$release" "the desktop stopped" || true
            else
                safer "$release" "the last start did not finish" || true
            fi
        elif ((crashes == 0)) && names again "$release"; then
            mv "$state/again" "$state/tried" 2>/dev/null && rm -f "$state/safe" || true
        fi
        { mkdir -p "$state" && echo "$release" >"$state/starting"; } 2>/dev/null || true
    fi
    [[ $(built_for "$release" | head -n1) != "$(hyprland_version)" ]] || fits=yes
    [[ ! $id ]] || { [[ $(safe_level "$release") == 0 ]] && ((crashes == 0)); } || fits=no
    [[ ! $id || ! -d ${pin%/*} ]] || printf '%s\n' "$id" "$release" "$fits" >"$pin"
    printf '%s\n' "$release" "$fits"
}
