// SPDX-License-Identifier: GPL-3.0-or-later
// Accessibility: text size of programs, pointer, on-screen keyboard. Read when a settings page asks (load()).
// The pointer is kept in access.json for the next login (hypr/hyprland/execs.lua).
// Same file in shell/profiles/services and prototype/profiles/services.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io

Scope {
    id: root

    property real textScale: 1
    property int pointerSize: 24
    property string pointerTheme: ""
    // Names of the installed pointer themes: each is also a colour
    property var pointerThemes: []
    // The program that draws the on-screen keyboard, "" when there is none
    property string keyboard: ""

    function load(): void {
        reader.running = true;
    }

    function setTextScale(value: real): void {
        root.textScale = Math.round(Math.max(1, Math.min(2.25, value)) * 20) / 20;
        later.restart();
    }

    function setPointer(theme: string, size: int): void {
        root.pointerTheme = theme;
        root.pointerSize = size;
        file.setText(JSON.stringify({ pointerTheme: theme, pointerSize: size }));
        Quickshell.execDetached(["sh", "-c", 'hyprctl setcursor "$1" "$2"; gsettings set org.gnome.desktop.interface cursor-theme "$1"; gsettings set org.gnome.desktop.interface cursor-size "$2"', "sh", theme, String(size)]);
    }

    function toggleKeyboard(): void {
        Quickshell.execDetached(["hyprctl", "eval", 'require("hyprland.tools").screen_keyboard()']);
    }

    // Not at every step of the slider
    Timer {
        id: later

        interval: 300
        onTriggered: Quickshell.execDetached(["gsettings", "set", "org.gnome.desktop.interface", "text-scaling-factor", String(root.textScale)])
    }

    Process {
        id: reader

        command: ["sh", "-c", 'g() { gsettings get org.gnome.desktop.interface "$1" 2>/dev/null | tr -d "\'"; }; echo "$(g text-scaling-factor)"; echo "$(g cursor-size)"; echo "$(g cursor-theme)"; for k in wvkbd-mobintl squeekboard; do command -v $k >/dev/null && { echo $k; break; }; done || true; echo --; for d in "$HOME/.icons" "${XDG_DATA_HOME:-$HOME/.local/share}/icons" /usr/share/icons; do for t in "$d"/*/cursors; do [ -d "$t" ] && basename "$(dirname "$t")"; done; done | sort -u']
        stdout: StdioCollector {
            onStreamFinished: {
                const [head, themes] = text.split("--\n");
                const lines = head.split("\n");
                root.textScale = Number(lines[0]) || 1;
                root.pointerSize = Number(lines[1]) || 24;
                root.pointerTheme = lines[2] ?? "";
                root.keyboard = lines[3] ?? "";
                root.pointerThemes = (themes ?? "").split("\n").filter(t => t && t !== "default");
            }
        }
    }

    FileView {
        id: file

        path: `${Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state"}/muda/access.json`
        preload: false
        atomicWrites: true
        printErrors: false
    }
}
