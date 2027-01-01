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
        const followed = [Wallpapers.current, Wallpapers.screenWallpapers];
        return Wallpapers.wallpaperForScreen(root.main?.name ?? "") || followed[0];
    }
    readonly property string picture: root.main ? root.services.wallpaper.stillOf(root.worn) : ""
    readonly property string size: root.main ? [root.main.width, root.main.height].map(side => Math.min(3840, Math.round(side * root.main.devicePixelRatio))).join(":") : ""
    readonly property var wanted: [root.look, root.services.clock.twelve ? "12" : "24", root.picture, root.size]
    property var left: ["", "", "", ""]

    function leave(): void {
        if (root.running || root.look === "" || root.wanted.join("\n") === root.left.join("\n"))
            return;
        const samePicture = root.wanted.slice(2).join("\n") === root.left.slice(2).join("\n");
        root.left = root.wanted;
        root.command = ["sh", "-c", `
            cd /run/muda-login 2>/dev/null || exit 0
            id=$(id -u)
            rmdir "$id.clock12" "$id.clock24" 2>/dev/null
            mkdir "$id.clock$4" 2>/dev/null
            mkdir "$id.$1" 2>/dev/null
            touch -ch "$id.$1" 2>/dev/null
            [ -n "$2" ] || exit 0
            new=$(mktemp "$PWD/$id.XXXXXX") || exit 0
            nice ffmpeg -v error -nostdin -y -i "file:$2" -frames:v 1 -vf "scale=$3:force_original_aspect_ratio=increase" -map_metadata -1 -q:v 4 -f mjpeg "$new" &&
                [ -s "$new" ] && mv -fT "$new" "$id.jpg" || rm -f "$new"
        `, "sh", root.look, samePicture ? "" : root.picture, root.size, root.wanted[1]];
        root.running = true;
    }

    onWantedChanged: Qt.callLater(root.leave)
    Component.onCompleted: root.leave()
    onExited: Qt.callLater(root.leave)
}
