// SPDX-License-Identifier: GPL-3.0-or-later
// Accessibility: text size of programs, pointer, on-screen keyboard. Read when a settings page asks (load()).
// Each style has its own pointer: modules/pointer/pointers.py, chosen with modules/pointer/PointerPicker.qml.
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
    // [{ id, name, picture, here }], and whether the user chose one for this style
    property var pointers: []
    property bool pointerChanged: false
    property string style: ""
    readonly property bool pointerBusy: pointer.running
    readonly property string pointerFolder: `${String(Quickshell.env("MUDA_MODULES_ROOT") || "") || Quickshell.shellPath("../modules")}/pointer`
    readonly property string pointerPicker: `file://${root.pointerFolder}/PointerPicker.qml`
    // The program that draws the on-screen keyboard, "" when there is none
    property string keyboard: ""
    property var stylePointers: []
    // Text of programs: { font, font_size, mono_font, mono_font_size }, and what of it the user chose
    property var fonts: ({ font: "", font_size: 10, mono_font: "", mono_font_size: 10 })
    property var ownFonts: ({})

    // The host writes them into the theme of the programs (themes/apply.py)
    signal fontsEdited

    function load(): void {
        reader.running = true;
        // A change that still waits answers with the list too
        if (!pointer.next)
            root.point(["list", root.style]);
    }

    // The style that is worn now. Its parent's pointer when it is made from another and names none of its own
    function wear(name: string, parent: string, own: var): void {
        const next = own.length > 0 || ["windows", "nothing", "default"].includes(name) ? name : parent || name;
        if (next === root.style && String(own) === String(root.stylePointers))
            return;
        root.style = next;
        root.stylePointers = own;
        root.point(["wear", next]);
    }

    function point(words: var): void {
        pointer.next = words;
        if (!pointer.running)
            pointer.go();
    }

    function setTextScale(value: real): void {
        root.textScale = Math.round(Math.max(1, Math.min(2.25, value)) * 20) / 20;
        later.restart();
    }

    // For this style; "" is its own again
    function setPointer(theme: string, size: int): void {
        root.pointerTheme = theme || root.pointerTheme;
        root.pointerSize = size;
        root.point(["set", root.style, theme, String(size)]);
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

        command: ["sh", "-c", 'g() { gsettings get org.gnome.desktop.interface "$1" 2>/dev/null | tr -d "\'"; }; echo "$(g text-scaling-factor)"; echo "$(g font-name)"; echo "$(g monospace-font-name)"; for k in wvkbd-mobintl squeekboard; do command -v $k >/dev/null && { echo $k; break; }; done || true']
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.split("\n");
                root.textScale = Number(lines[0]) || 1;
                const [font, size] = root.splitFont(lines[1] ?? "");
                const [mono, monoSize] = root.splitFont(lines[2] ?? "");
                root.fonts = { font: font, font_size: size, mono_font: mono, mono_font_size: monoSize };
                root.keyboard = lines[3] ?? "";
            }
        }
    }

    Process {
        id: pointer

        property var next: null

        function go(): void {
            pointer.command = ["python3", "-B", `${root.pointerFolder}/pointers.py`, ...pointer.next, ...root.stylePointers];
            pointer.next = null;
            pointer.running = true;
        }

        onExited: if (pointer.next)
            pointer.go()
        stdout: StdioCollector {
            onStreamFinished: {
                if (text.trim() === "")
                    return;
                const now = JSON.parse(text);
                if (now.style !== root.style)
                    return;
                root.pointers = now.all;
                root.pointerTheme = now.theme;
                root.pointerSize = now.size;
                root.pointerChanged = now.changed;
            }
        }
        stderr: StdioCollector {
            onStreamFinished: if (text.trim() !== "")
                console.warn(`[pointer] ${text.trim().split("\n").pop()}`)
        }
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
