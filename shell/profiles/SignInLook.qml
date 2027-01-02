// SPDX-License-Identifier: GPL-3.0-or-later
// What the session leaves for the sign-in that comes after it, where Muda's own is installed (login/install): the look as an
// empty folder UID.LOOK in /run/muda-login, its clock as UID.clock12 or UID.clock24, and the wallpaper of the main screen as UID.jpg, made anew by us and readable by
// nobody else. login/muda/Main.qml and login/common/pictures.py take it.
import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia.Scheme

Process {
    id: root

    required property var services
    required property string look

    readonly property ShellScreen main: Quickshell.screens.find(s => s.name === root.services.displays.main) ?? Quickshell.screens[0] ?? null
    readonly property string worn: {
        const all = root.services.wallpaper;
        const own = all?.forScreen(root.main?.name ?? "") || all?.current || Wallpapers.wallpaperForScreen(root.main?.name ?? "") || Wallpapers.current || "";
        return own ? (all?.stillOf(own) || own) : "";
    }
    readonly property string picture: root.main ? root.worn : ""
    readonly property string avatarPath: {
        const raw = String(root.services.system?.avatar ?? "");
        if (!raw.startsWith("file://"))
            return "";
        return raw.slice(7).replace(/\?.*$/, "").split("/").map(decodeURIComponent).join("/");
    }
    readonly property string size: root.main ? [root.main.width, root.main.height].map(side => Math.min(3840, Math.round(side * root.main.devicePixelRatio))).join(":") : ""
    readonly property string dpi: root.main ? String(Math.min(288, Math.max(72, Math.round(96 * root.main.devicePixelRatio)))) : "96"
    readonly property string screenMode: {
        if (!root.main)
            return "";
        const cleanName = String(root.main.name ?? "").replace(/[^A-Za-z0-9_-]/g, "");
        const w = Math.round(root.main.width * root.main.devicePixelRatio);
        const h = Math.round(root.main.height * root.main.devicePixelRatio);
        return cleanName !== "" && w > 0 && h > 0 ? `${cleanName}_${w}x${h}` : "";
    }
    readonly property string accentHex: {
        const raw = String(root.services.accent?.color ?? "").replace(/^#/, "").toLowerCase();
        const hex6 = raw.length === 8 ? raw.slice(2) : raw;
        return /^[0-9a-f]{6}$/.test(hex6) ? hex6 : "";
    }
    readonly property var wanted: [root.look, root.services.clock.twelve ? "12" : "24", root.picture, root.size, root.avatarPath, root.dpi, root.screenMode, root.accentHex]
    property var left: ["", "", "", "", "", "", "", ""]

    function leave(): void {
        if (root.running || root.look === "" || root.wanted.join("\n") === root.left.join("\n"))
            return;
        const samePicture = root.wanted.slice(2, 4).join("\n") === root.left.slice(2, 4).join("\n");
        const sameAvatar = root.wanted[4] === root.left[4];
        root.left = root.wanted;
        root.command = ["sh", "-c", `
            cd /run/muda-login 2>/dev/null || exit 0
            id=$(id -u)
            markers="${XDG_STATE_HOME:-$HOME/.local/state}/muda/signin-markers"
            if [ -r "$markers" ]; then
                while IFS= read -r old_dir; do
                    case $old_dir in
                        "$id".dpi* | "$id".mode_* | "$id".accent_*) rmdir "$old_dir" 2>/dev/null || true ;;
                    esac
                done <"$markers"
            fi
            rmdir "$id.clock12" "$id.clock24" 2>/dev/null || true
            mkdir "$id.clock$4" 2>/dev/null || true
            [ -z "$6" ] || mkdir "$id.dpi$6" 2>/dev/null || true
            [ -z "$7" ] || mkdir "$id.mode_$7" 2>/dev/null || true
            [ -z "$8" ] || mkdir "$id.accent_$8" 2>/dev/null || true
            mkdir -p "${markers%/*}" 2>/dev/null || true
            printf '%s\n' "$id.dpi$6" "$id.mode_$7" "$id.accent_$8" >"$markers" 2>/dev/null || true
            mkdir "$id.$1" 2>/dev/null || true
            touch -ch "$id.$1" 2>/dev/null || true
            if [ "$9" = "1" ]; then
                if [ -n "$5" ]; then
                    newface=$(mktemp "$PWD/$id.face.XXXXXX") &&
                    nice ffmpeg -v error -nostdin -y -i "file:$5" -frames:v 1 -vf "scale=384:384:force_original_aspect_ratio=increase,crop=384:384" -map_metadata -1 -q:v 2 -f mjpeg "$newface" &&
                        [ -s "$newface" ] && mv -fT "$newface" "$id.face.jpg" || rm -f "$newface"
                else
                    rm -f "$id.face.jpg"
                fi
            fi
            [ -n "$2" ] || exit 0
            w=\${3%%:*}
            h=\${3##*:}
            new=$(mktemp "$PWD/$id.XXXXXX") || exit 0
            nice ffmpeg -v error -nostdin -y -i "file:$2" -frames:v 1 -vf "scale=$w:$h:force_original_aspect_ratio=increase,crop=$w:$h" -map_metadata -1 -q:v 2 -f mjpeg "$new" &&
                [ -s "$new" ] && mv -fT "$new" "$id.jpg" || rm -f "$new"
        `, "sh", root.look, samePicture ? "" : root.picture, root.size, root.wanted[1], root.avatarPath, root.dpi, root.screenMode, root.accentHex, sameAvatar ? "0" : "1"];
        root.running = true;
    }

    onWantedChanged: Qt.callLater(root.leave)
    Component.onCompleted: root.leave()
    onExited: Qt.callLater(root.leave)
}
