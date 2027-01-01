# SPDX-License-Identifier: GPL-3.0-or-later
# From: bin/muda, its part of this subject

doctor() {
    local bad=0 now release name what
    echo "System"
    now=$(versions)
    while read -r name what; do
        if [[ $what ]]; then echo "  $name $what"; else echo "  MISSING  $name: not installed, or it does not run (built for another Qt?)"; bad=1; fi
    done <<<"$now"

    echo "Needed to build and check"
    what=$(lacking)
    [[ ! $what ]] || { echo "$what"; bad=1; }
    ((bad)) || echo "  all there"

    echo "Optional"
    while read -r name what; do
        command -v "$name" >/dev/null || echo "  without $name: $what"
    done <<'LIST'
grim no screenshots
wf-recorder no screen recording (gpu-screen-recorder does it too)
tesseract no text from pictures
zbarimg no QR codes from pictures
wl-paste no clipboard history
cliphist no clipboard history
wl-clip-persist what was copied is gone when its program closes
notify-send no messages from scripts
Xwayland no older (X11) programs, many games among them
xrandr older (X11) games may open on the wrong one of several screens
xrdb older (X11) programs are blurred on a scaled screen
LIST
    # portal: what programs ask the desktop for
    while read -r name what; do
        [[ -e /usr/share/xdg-desktop-portal/portals/$name.portal ]] || echo "  without xdg-desktop-portal-$name: $what"
    done <<'LIST'
hyprland no screen sharing in Discord, OBS and browsers
gtk no file chooser in Flatpak programs, and they do not follow dark mode
LIST
    compgen -G "/usr/lib/polkit-*/polkit-*-agent-1" >/dev/null || compgen -G "/usr/lib/polkit-*-agent-1" >/dev/null ||
        echo "  without a polkit agent: no password prompt in styles that have none of their own"

    echo "Release"
    if release=$(current); then
        case $(safe_level "$release") in
            0) echo "  starts with everything" ;;
            1) echo "  SAFE 1   no compositor plugins, modules or styles of your own" ;;
            2) echo "  SAFE 2   default style, no modules, no compositor plugins" ;;
            3) echo "  SAFE 3   only a bar with a way out" ;;
        esac
        [[ $(safe_level "$release") == 0 ]] || echo "           because $(tail -n 1 "$state/safe"); everything again: muda shell retry"
        echo "  ${release##*/} ($(cat "$share/channel" 2>/dev/null || echo "no channel"))"
        [[ $(built_for "$release") == "$now" ]] || { echo "  STALE    built for another system; run 'muda rebuild'"; bad=1; }
        what=$(missing_libs "$release" | tr '\n' ' ')
        [[ ! $what ]] || { echo "  BROKEN   libraries gone: $what- run 'muda rebuild'"; bad=1; }
        for name in minimize-request/minimize-request.so screen-edges/screen-edges.so ../build/plugins/dynamic-cursors.so; do
            [[ -e $release/plugins/$name ]] || echo "  without plugin $(basename "$name" .so)"
        done
        echo "  kept: $(earlier | tr '\n' ' ')"
        [[ -e $share/beside ]] || is_ours || { echo "  NOT USED $hypr/hyprland.lua is not ours; run 'muda install'"; bad=1; }
        [[ ! -e $config/quickshell/caelestia ]] || echo "  $config/quickshell/caelestia hides our shell from the caelestia command"
    else
        echo "  nothing installed"
        release=$tree
    fi
    if [[ -e $release/shell/profiles/modules_engine.py ]]; then
        echo "Modules"
        python3 "$release/shell/profiles/modules_engine.py" doctor 2>&1 | sed 's/^/  /' || true
    fi
    return "$bad"
}
