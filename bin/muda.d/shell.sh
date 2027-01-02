# SPDX-License-Identifier: GPL-3.0-or-later
# From: bin/muda, its part of this subject

# `qs list` also succeeds when nothing runs
shell_runs() { qs -p "$(shell_dir "$1")" list -j 2>/dev/null | grep -q '"pid"'; }

shows() { [[ $(cat "$runtime/muda-shell.up" 2>/dev/null) == "$1" ]]; } # process of the shell
shell_dir() { echo "$1/build/prefix/etc/xdg/quickshell/caelestia"; }

# A message that comes while no shell runs makes D-Bus start any other notification program there is, which then keeps the
# place. It is ended, not disabled: another desktop may want it. What shows on another screen of the same user stays
screen_of() { # process; the socket of its Wayland
    local line run='' name=''
    while IFS= read -r -d '' line; do
        case $line in XDG_RUNTIME_DIR=*) run=${line#*=} ;; WAYLAND_DISPLAY=*) name=${line#*=} ;; esac
    done 2>/dev/null <"/proc/$1/environ"
    [[ -z $name || $name == /* ]] || name=$run/$name
    echo "$name"
}

screen_lives() { # process, socket: whoever draws there holds the lock beside it
    local lock=/proc/$1/root$2.lock
    [[ -e $lock ]] && ! flock -n "$lock" true 2>/dev/null
}

own_notices() { # process of the shell
    local at owner unit screen
    for at in 2 4 12; do
        sleep "$at"
        kill -0 "$1" 2>/dev/null || return 0
        owner=$(busctl --user call org.freedesktop.DBus /org/freedesktop/DBus org.freedesktop.DBus GetConnectionUnixProcessID s org.freedesktop.Notifications 2>/dev/null) || continue
        owner=${owner#u }
        [[ $owner =~ ^[0-9]+$ && $owner != "$1" ]] || continue
        screen=$(screen_of "$owner") || screen=''
        [[ -z $screen || $screen == "$(screen_of "$1")" ]] || ! screen_lives "$owner" "$screen" || continue
        unit=$(grep -oE '[^/]+\.service$' "/proc/$owner/cgroup" 2>/dev/null | tail -1) || unit=''
        say "notifications were held by $(cat "/proc/$owner/comm" 2>/dev/null)"
        case $unit in '' | user@*) kill "$owner" 2>/dev/null || true ;; *) systemctl --user stop "$unit" || true ;; esac
    done
}

# Everybody who writes there appends, so the file can be cut under them
bound_log() { # process of the shell, file: when it is too long, its newest part stays
    local newest
    [[ -f $2 ]] || return 0
    while sleep 300 && kill -0 "$1" 2>/dev/null; do
        (($(stat -c %s "$2" 2>/dev/null || echo 0) > log_most)) || continue
        newest=$(tail -c "$log_keeps" "$2" | tr -d '\0' | tail -n +2)
        : >"$2"
        printf '%s\n' "$newest" >>"$2"
    done
}

shell_malloc_conf() {
    local k v mem=16000000
    while read -r k v _; do
        [[ $k == MemTotal: ]] && { mem=$v; break; }
    done </proc/meminfo 2>/dev/null || true
    if ((mem <= 8500000)); then
        echo "background_thread:false,narenas:1,dirty_decay_ms:1000,muzzy_decay_ms:0,tcache_max:4096"
    else
        echo "background_thread:false,narenas:2,dirty_decay_ms:1500,muzzy_decay_ms:0,tcache_max:8192"
    fi
}

shell_hw_decode() {
    local d drv
    for d in /sys/class/drm/renderD*/device/driver; do
        drv=$(readlink "$d" 2>/dev/null) || continue
        case ${drv##*/} in amdgpu | i915 | xe) echo "vaapi"; return ;; esac
    done
}

# The parent of the shell for as long as it runs. When the shell ends by itself, it starts again
run_shell() { # folder release
    local pid log keeper ends=$runtime/muda-shell.ends now zone hwdec
    log=$(realpath "/proc/$$/fd/1" 2>/dev/null) || log='' # a pipe has no path
    # With the system clock in UTC (security), the shell alone shows the local time
    zone=''
    [[ ! -r /run/muda-net/status.json ]] || zone=$(jq -r '.zone // ""' /run/muda-net/status.json 2>/dev/null) || zone=''
    [[ ! $zone =~ ^[A-Za-z0-9_+/-]+$ ]] || export TZ=$zone MUDA_ZONE=$zone
    # Quickshell watches only the folders of programs that are there when it starts: https://git.outfoxxed.me/quickshell/quickshell/src/branch/master/src/core/desktopentrymonitor.cpp
    mkdir -p "${XDG_DATA_HOME:-$HOME/.local/share}/applications" || true
    hwdec=${QT_FFMPEG_DECODING_HW_DEVICE_TYPES:-$(shell_hw_decode)}
    MALLOC_CONF=${MALLOC_CONF:-$(shell_malloc_conf)} \
        LP_NUM_THREADS=${LP_NUM_THREADS:-2} OMP_NUM_THREADS=${OMP_NUM_THREADS:-2} \
        ${hwdec:+QT_FFMPEG_DECODING_HW_DEVICE_TYPES="$hwdec"} \
        qs -p "$1" --no-detailed-logs &
    pid=$!
    echo "$pid" >"$runtime/muda-shell.pid"
    [[ $1 == */shell/rescue ]] || own_notices "$pid" & # the rescue shell shows no messages itself
    bound_log "$pid" "$log" &
    keeper=$!
    wait "$pid" || true
    pkill -P "$keeper" 2>/dev/null || true # its pause; then it sees that the shell is gone
    # Not shown yet is for start_shell; `muda shell stop` takes the file away
    shows "$pid" || return 0
    sleep 1
    shows "$pid" || return 0 # stopped, or started by somebody else
    rm -f "$runtime/muda-shell.up"
    hyprctl version >/dev/null 2>&1 || return 0 # logged out
    now=$(date +%s)
    { awk -v since=$((now - 60)) '$1 > since' "$ends" 2>/dev/null || true; echo "$now"; } >"$ends.new"
    mv "$ends.new" "$ends"
    if (($(wc -l <"$ends") > 3)); then
        rm -f "$ends"
        safer "$2" "it ended four times in a minute" || true
        plugins_now no
    fi
    MUDA_RELEASE=$2 exec "$tree/bin/muda" shell start
}

draws() { [[ $(hyprctl -j layers 2>/dev/null) =~ \"pid\":\ $1[^0-9] ]]; }
answers() { timeout 5 qs ipc --pid "$1" call lock isLocked >/dev/null 2>&1; }

# On the screen for long enough: this start was a good one
settle() { # process folder release
    sleep "${MUDA_SETTLE:-20}"
    shows "$1" && kill -0 "$1" 2>/dev/null || return 0
    draws "$1" || answers "$1" || return 0
    rm -f "$state/starting" "$state/missed"
    [[ $(safe_level "$3") == 0 ]] || names tried "$3" || echo "$3" >"$state/again"
    if [[ $2 == "$3"/* && $(safe_level "$3") == 0 ]] && ! worked "$3"; then
        { tail -n 9 "$state/good" 2>/dev/null || true; echo "${3##*/}"; } >"$state/good.new" && mv "$state/good.new" "$state/good"
    fi
}

start_shell() { # release; true once it shows
    local r=$1 pid='' log=$state/shell.log level dir wanted
    wanted=${MUDA_RELEASE:-$(current)} # an older one may have to stand in for it
    level=$(safe_level "$wanted")
    dir=$(shell_dir "$r")
    ((level < 3)) || dir=$r/shell/rescue
    mkdir -p "$state" || true
    # The next start is often the first moment after a death: what the shell said last says why
    [[ ! -s $log ]] || (umask 077; tail -n 100 "$log" >"$state/.shell-before.new" && mv "$state/.shell-before.new" "$state/shell-before.log") 2>/dev/null || true
    (umask 077; : >"$log" && chmod 600 "$log") 2>/dev/null || log=$runtime/muda-shell.log # the disk is full
    # The colour library writes the files of fifteen other programs unless this file says no: they are the user's
    if [[ ! -s $config/caelestia/config.json ]]; then
        mkdir -p "$config/caelestia" || true
        replace "$config/caelestia/config.json" printf '{"theme":{"targets":{%s}}}\n' "$(printf '"%s":false,' terminal hypr discord spicetify pandora fuzzel btop nvtop \
            htop gtk qt warp chromium zed | sed 's/$/"cava":false/')" || true
    fi
    rm -f "$runtime"/muda-shell.{pid,up}
    (
        qml=$r/build/prefix/lib/qt6/qml
        # Asked for in a terminal of Muda, the path still has the qml-local of the shell that runs: its older files would win
        given=$(tr : '\n' <<<"${QML_IMPORT_PATH:-}" | grep -v '/qml-local$' | paste -sd:) || true
        export QML_IMPORT_PATH=$qml${given:+:$given}
        export QML2_IMPORT_PATH=$QML_IMPORT_PATH
        # The short way to the same files, see shell/shell.qml
        unset MUDA_LOCAL_QML
        if [[ ${MUDA_DEV:-} != 1 && ! ${plain:-} && -e $r/build/prefix/lib/qt6/qml-local/qs/start/Main.qml ]]; then
            qml=$(realpath "$r/build/prefix/lib/qt6/qml-local") # as Qt writes it, or files load twice
            export MUDA_LOCAL_QML=$qml/qs QML_IMPORT_PATH=$qml:$QML_IMPORT_PATH QML2_IMPORT_PATH=$qml:$QML_IMPORT_PATH
        fi
        export MUDA_THEMES_SCRIPT=$r/themes/apply.py
        # Beside another desktop the look of GTK and Qt programs belongs to both: only when asked for
        [[ ! -e $share/beside || -e $user/app-themes ]] || export MUDA_THEMES_SCRIPT=$r/themes/keep.py
        export MUDA_MODULES_ROOT=$r/modules MUDA_PROFILES_ROOT=$r/prototype/profiles MUDA_RELEASE=$r
        [[ -w $r/build ]] || export MUDA_TWINDESK_DIR=$share/twindesk/current # no link to it in a release of root
        export MUDA_SAFE=$level
        # Without a graphics card a picture takes over 100 ms, Qt then holds the window for covered and draws all of it anew, for ever:
        # https://github.com/qt/qtbase/blob/v6.12.1/src/plugins/platforms/wayland/qwaylandwindow.cpp (mFrameCallbackTimeout)
        compgen -G '/dev/dri/renderD*' >/dev/null || export QT_WAYLAND_FRAME_CALLBACK_TIMEOUT=1000
        ((level < 2)) || export MUDA_PROFILE=none
        exec setsid "$tree/bin/muda" shell run "$dir" "$wanted"
    ) >>"$log" 2>&1 </dev/null &
    for _ in {1..150}; do
        sleep 0.1
        [[ $pid ]] || pid=$(cat "$runtime/muda-shell.pid" 2>/dev/null) || continue
        # Without the file it did not die, `muda shell stop` ended it
        kill -0 "$pid" 2>/dev/null || { [[ -e $runtime/muda-shell.pid ]] || return 0; rm -f "$runtime/muda-shell.pid"; return 1; }
        ! draws "$pid" || break
    done
    [[ $pid ]] || return 1
    # Alive but nothing on screen: the user may have turned everything off
    # In one step, so that a stop at this moment is not taken for a crash
    mv "$runtime"/muda-shell.{pid,up} 2>/dev/null || return 0
    settle "$pid" "$dir" "$wanted" </dev/null >/dev/null 2>&1 &
}

# xdg-desktop-portal asked for before Hyprland is up finds no helper and offers screen sharing as version 0 until it ends
portal_of_this_session() {
    local unit=xdg-desktop-portal.service pid
    pid=$(systemctl --user show -P MainPID "$unit" 2>/dev/null) || return 0
    [[ ${pid:-0} != 0 && -r /proc/$pid/environ ]] || return 0
    ! grep -zqxF "HYPRLAND_INSTANCE_SIGNATURE=$HYPRLAND_INSTANCE_SIGNATURE" "/proc/$pid/environ" || return 0
    systemctl --user reset-failed 'xdg-desktop-portal*' 'plasma-xdg-desktop-portal*' 2>/dev/null || true
    systemctl --user --no-block try-restart "$unit" || true
}

# The programs of ~/.config/autostart and /etc/xdg/autostart. Plasma and GNOME start them through
# their own systemd target, Hyprland has none. It ends the session target itself at logout
login_apps() {
    local unit=muda-session.target dir=$runtime/systemd/user mark=$runtime/muda-login-apps # muda-session belongs to session()
    [[ ${HYPRLAND_INSTANCE_SIGNATURE:-} ]] && command -v systemctl >/dev/null || return 0
    if systemctl --user is-active --quiet graphical-session.target; then
        # Ours but of another Hyprland: that one crashed and could not end it.
        # Stopping the target of anybody else, such as uwsm, would end the session
        systemctl --user is-active --quiet "$unit" || return 0
        [[ -e $mark && $(<"$mark") != "$HYPRLAND_INSTANCE_SIGNATURE" ]] || return 0
        timeout 10 systemctl --user stop graphical-session.target || true
    fi
    echo "$HYPRLAND_INSTANCE_SIGNATURE" >"$mark"
    mkdir -p "$dir"
    cat >"$dir/$unit" <<'U'
[Unit]
Description=Muda desktop session
BindsTo=graphical-session.target
Wants=graphical-session-pre.target xdg-desktop-autostart.target
After=graphical-session-pre.target
Before=graphical-session.target xdg-desktop-autostart.target
U
    systemctl --user import-environment XDG_MENU_PREFIX XDG_CONFIG_DIRS XDG_SESSION_TYPE 2>/dev/null || true
    portal_of_this_session
    systemctl --user daemon-reload && systemctl --user --no-block start "$unit" ||
        say "the programs that start at login could not be started" >&2
}

# The bar of level 3 has no updates, and a repaired Muda is the way out of it
update_alone() {
    local before
    before=$(current)
    for _ in {1..5}; do # the network comes after the sign-in
        python3 "$tree/modules/updates/updates.py" status | jq -e '.settings.autoMuda and (.low | not) and .settings.pausedUntil < now' >/dev/null || return 0
        ! "$tree/bin/muda" update --alone || break
        sleep 60
    done
    [[ $(current) == "$before" ]] || tell 5 "a new version is ready. Log out and in to use it."
}

shell() {
    local action=${1:-start} release r started='' dir
    release=${MUDA_RELEASE:-$(current)} || die "nothing is installed"
    # Called from a shell in safe mode: its style is ours, not what the user asked for
    [[ $action == run || ! ${MUDA_SAFE+set} ]] || export MUDA_PROFILE=${MUDA_PROFILE_ASKED:-}
    [[ $action == run ]] || export MUDA_PROFILE_ASKED=${MUDA_PROFILE:-}
    # A shutdown: Hyprland gets the same signal and tells nobody. From the first moment on, not only once the shell runs
    [[ $action != start && $action != run ]] || trap 'ended; exit' TERM HUP
    case $action in
        start) ;;
        run) run_shell "$2" "$3"; return ;;
        update) update_alone; return ;;
        stop | restart | safe | retry)
            # What it said about the start before is over; asked while the shell that shows it still runs
            if [[ $action == retry && -s $runtime/muda-safe.note ]]; then
                gdbus call --session -d org.freedesktop.Notifications -o /org/freedesktop/Notifications \
                    -m org.freedesktop.Notifications.CloseNotification "$(<"$runtime/muda-safe.note")" >/dev/null 2>&1 || true
                rm -f "$runtime/muda-safe.note"
            fi
            rm -f "$runtime"/muda-shell.{pid,up}
            for dir in "$releases"/*/; do
                dir=$(realpath "$dir")
                qs -p "$(shell_dir "$dir")" kill >/dev/null 2>&1 || true
                qs -p "$dir/shell/rescue" kill >/dev/null 2>&1 || true
            done
            [[ $action != stop ]] || return 0
            # Closing takes a moment, and a start that still sees the old one does nothing
            for _ in {1..50}; do shell_runs "$release" || break; sleep 0.1; done
            if [[ $action == safe ]]; then
                safer "$release" "you asked for it"
                plugins_now no
            elif [[ $action == retry ]]; then
                rm -f "$state"/{safe,again,tried,missed} "$runtime/muda-shell.ends"
                echo "$release" >"$state/starting"
                [[ $(built_for "$release" | head -n1) != "$(hyprland_version)" ]] || plugins_now yes
            fi
            ;;
        *) die "shell start, stop, restart, safe or retry" ;;
    esac

    ! shell_runs "$release" || { say "the shell is running"; return; }
    local -a tries=("$release")
    while read -r r; do
        r=$(realpath -e "$releases/$r" 2>/dev/null) || continue
        [[ $r == "$release" ]] || ! is_ok "$r" || tries+=("$r")
    done < <(tac "$share/history" 2>/dev/null)
    for r in "${tries[@]}"; do
        if start_shell "$r"; then started=$r; break; fi
        # Quickshell finding the files itself, in case a qmldir is wrong (tools/build/local-qml.py)
        if [[ -e $r/build/prefix/lib/qt6/qml-local/qs && ${MUDA_DEV:-} != 1 ]] && plain=1 start_shell "$r"; then started=$r; break; fi
        # The chosen style may be what breaks it
        if MUDA_PROFILE=none start_shell "$r"; then
            started=$r
            tell 0 "the shell only starts without your style; choose another one in Settings"
            break
        fi
    done

    if [[ ! $started ]]; then
        tell 3 "the shell does not start. A terminal opens with what is wrong."
        for r in foot kitty alacritty konsole xterm; do
            command -v "$r" >/dev/null || continue
            setsid "$r" -e bash -c '"$0" doctor; exec bash' "$tree/bin/muda" >/dev/null 2>&1 &
            break
        done
    elif [[ $started != "$release" ]]; then
        if worked "$release" || ! go_back "$release" >/dev/null; then
            tell 0 "the shell of this release does not start, using the one of ${started##*/}"
        fi
    fi
    # Hyprland ended while it was locked: it stays closed until our lock takes over
    [[ ! -e $runtime/muda-locked ]] || { rm -f "$runtime/muda-locked"; hyprctl dispatch 'hl.dsp.global("caelestia:lock")' >/dev/null 2>&1 || true; }
    [[ ! $started ]] || tell_safe "$(safe_level "$release")"
    # After the shell, so that its tray is there for them
    [[ $action != start ]] || login_apps
    # In a group of its own: a compiler is not a part of the desktop that has to stay in memory
    r=$tree/shell/assets/run-app.sh
    [[ $(safe_level "$release") != 3 ]] || setsid "$r" nice -n 19 "$tree/bin/muda" shell update >"$state/update.log" 2>&1 </dev/null &
    # Only a changed system is worth a rebuild
    if [[ $(built_for "$release") != "$(versions)" || $(missing_libs "$release") ]]; then
        tell 1 "Hyprland, Qt or Quickshell changed. Rebuilding in the background for the next login."
        mkdir -p "$state"
        setsid "$r" bash -c 'nice -n 19 "$0" rebuild || hyprctl notify 3 15000 0 "muda: the rebuild failed, see $1"' \
            "$tree/bin/muda" "$state/rebuild.log" >"$state/rebuild.log" 2>&1 </dev/null &
    fi
    [[ $started ]]
}
