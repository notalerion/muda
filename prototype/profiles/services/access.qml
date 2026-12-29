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
    // Text of programs: { font, font_size, mono_font, mono_font_size }, and what of it the user chose
    property var fonts: ({ font: "", font_size: 10, mono_font: "", mono_font_size: 10 })
    property var ownFonts: ({})

    // The host writes them into the theme of the programs (themes/apply.py)
    signal fontsEdited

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

    // Null: as the style has them
    function setFonts(changes: var): void {
        root.ownFonts = changes ? Object.assign({}, root.ownFonts, changes) : {};
        root.fonts = Object.assign({}, root.fonts, root.ownFonts);
        fontsFile.setText(JSON.stringify(root.ownFonts));
        root.fontsEdited();
        if (!changes)
            again.restart();
    }

    // "Noto Sans Bold 10": the last word is the size
    function splitFont(text: string): var {
        const m = /^(.*?),?\s+(\d+(?:\.\d+)?)$/.exec(text.trim());
        return m ? [m[1], Math.round(Number(m[2]))] : [text.trim(), 10];
    }

    // The style's own come back a moment later
    Timer {
        id: again

        interval: 3000
        onTriggered: root.load()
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

        command: ["sh", "-c", 'g() { gsettings get org.gnome.desktop.interface "$1" 2>/dev/null | tr -d "\'"; }; echo "$(g text-scaling-factor)"; echo "$(g cursor-size)"; echo "$(g cursor-theme)"; echo "$(g font-name)"; echo "$(g monospace-font-name)"; for k in wvkbd-mobintl squeekboard; do command -v $k >/dev/null && { echo $k; break; }; done || true; echo --; for d in "$HOME/.icons" "${XDG_DATA_HOME:-$HOME/.local/share}/icons" /usr/share/icons; do for t in "$d"/*/cursors; do [ -d "$t" ] && basename "$(dirname "$t")"; done; done | sort -u']
        stdout: StdioCollector {
            onStreamFinished: {
                const [head, themes] = text.split("--\n");
                const lines = head.split("\n");
                root.textScale = Number(lines[0]) || 1;
                root.pointerSize = Number(lines[1]) || 24;
                root.pointerTheme = lines[2] ?? "";
                const [font, size] = root.splitFont(lines[3] ?? "");
                const [mono, monoSize] = root.splitFont(lines[4] ?? "");
                root.fonts = { font: font, font_size: size, mono_font: mono, mono_font_size: monoSize };
                root.keyboard = lines[5] ?? "";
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

    FileView {
        id: fontsFile

        path: `${Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state"}/muda/program-fonts.json`
        atomicWrites: true
        printErrors: false
        onLoaded: {
            try {
                root.ownFonts = JSON.parse(text());
            } catch (e) {}
        }
    }
}
