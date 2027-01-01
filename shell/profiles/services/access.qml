// SPDX-License-Identifier: GPL-3.0-or-later
// Accessibility: text size of programs, pointer, on-screen keyboard. Read when a settings page asks (load()).
// Each style has its own pointer: modules/pointer/pointers.py, chosen with modules/pointer/PointerPicker.qml.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Caelestia.Config
import Caelestia.I18n
import Caelestia.Services
import qs.services
import qs.utils

Scope {
    id: root

    property real textScale: 1
    // Our own boxes are as high as in the original and hold letters of this size; larger ones would be cut
    readonly property real shellText: Math.max(1, Math.min(1.5, root.textScale))
    onShellTextChanged: Tokens.setTextScale(root.shellText)
    property int pointerSize: 24
    property string pointerTheme: ""
    // [{ id, name, picture, here }], and whether the user chose one for this style
    property var pointers: []
    property bool pointerChanged: false
    property string style: ""
    readonly property bool pointerBusy: pointer.busy
    readonly property string pointerFolder: `${Paths.modules}/pointer`
    readonly property string pointerPicker: `file://${root.pointerFolder}/PointerPicker.qml`
    // The program that draws the on-screen keyboard, "" when there is none
    readonly property var screenKeys: ScreenKeys
    readonly property var colourFilter: ColourFilter
    readonly property var findPointer: FindPointer
    readonly property var pointerKeys: PointerKeys
    readonly property var noticeFlash: NoticeFlash
    readonly property var highContrast: HighContrast
    property var foundPointer: null
    property var notifications: null
    property var stylePointers: []
    // Text of programs: { font, font_size, mono_font, mono_font_size }, and what of it the user chose
    property var fonts: ({ font: "", font_size: 10, mono_font: "", mono_font_size: 10 })
    readonly property alias ownFonts: fontsFile.stored
    property bool wantsShippedFonts: false
    readonly property list<string> scaleKey: ["org.gnome.desktop.interface", "text-scaling-factor"]

    // The host writes them, and the size of the text, into the theme of the programs (themes/apply.py)
    signal fontsEdited

    Component.onCompleted: scaling.call(["get", ...root.scaleKey], said => root.textScale = Number(said.text) || 1, null)

    function load(): void {
        reader.call(["-c", `g() { gsettings get org.gnome.desktop.interface "$1" 2>/dev/null | tr -d "'"; }
            echo "$(g text-scaling-factor)"; echo "$(g font-name)"; echo "$(g monospace-font-name)"`], said => {
            const lines = said.text.split("\n");
            root.textScale = Number(lines[0]) || 1;
            const [font, size] = root.splitFont(lines[1] ?? "");
            const [mono, monoSize] = root.splitFont(lines[2] ?? "");
            root.fonts = { font: font, font_size: size, mono_font: mono, mono_font_size: monoSize };
        }, null);
        // A change that still waits answers with the list too
        if (pointer.queue.length === 0)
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
        pointer.call([...words, ...root.stylePointers], now => {
            if (now.style !== root.style)
                return;
            root.pointers = now.all;
            root.pointerTheme = now.theme;
            root.pointerSize = now.size;
            root.pointerChanged = now.changed;
        }, null);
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
        fontsFile.put(changes ? Object.assign({}, root.ownFonts, changes) : {});
        root.fonts = Object.assign({}, root.fonts, root.ownFonts);
        root.fontsEdited();
        root.wantsShippedFonts = !changes;
    }

    function programsDressed(): void {
        if (!root.wantsShippedFonts)
            return;
        root.wantsShippedFonts = false;
        root.load();
    }

    Connections {
        target: PointerKeys

        function onSwitched(): void {
            root.notifications.tell(PointerKeys.on ? Tr.tr("Mouse keys are on") : Tr.tr("Mouse keys are off"), PointerKeys.on ? PointerKeys.sentence : "", "input-mouse");
        }
    }

    Connections {
        target: FindPointer

        function onFound(screenName: string, x: real, y: real): void {
            const screen = Quickshell.screens.find(s => s.name === screenName);
            root.foundPointer = screen ? { screen: screen, at: Qt.point(x, y) } : null;
        }
    }

    Variants {
        model: root.foundPointer ? [root.foundPointer] : []

        PointerRings {
            onDone: root.foundPointer = null
        }
    }

    Binding {
        target: NoticeFlash
        property: "watched"
        value: Boolean(root.notifications?.recording || root.notifications?.sharing)
    }

    Variants {
        model: NoticeFlash.showing && !SessionManager.locked ? Quickshell.screens : []

        FlashWindow {}
    }

    // "Noto Sans Bold 10": the last word is the size
    function splitFont(text: string): var {
        const m = /^(.*?),?\s+(\d+(?:\.\d+)?)$/.exec(text.trim());
        return m ? [m[1], Math.round(Number(m[2]))] : [text.trim(), 10];
    }

    // Not at every step of the slider
    Timer {
        id: later

        interval: 300
        onTriggered: scaling.call(["set", ...root.scaleKey, String(root.textScale)], () => root.fontsEdited(), null)
    }

    HelperProcess {
        id: scaling

        script: "gsettings"
        text: true
        latest: true
    }

    HelperProcess {
        id: reader

        script: "sh"
        text: true
    }

    HelperProcess {
        id: pointer

        script: `file://${root.pointerFolder}/pointers.py`
        latest: true
    }

    Kept {
        id: fontsFile

        name: "program-fonts"
    }
}
