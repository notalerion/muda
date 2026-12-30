// SPDX-License-Identifier: GPL-3.0-or-later
// Colours and fonts of the style in use, under the names modules/twins/kit reads, so its parts work in every face
import QtQuick
import Quickshell
import Quickshell.Io

Item {
    id: root

    property string style: "default"    // default | nothing | windows
    property var frame: null            // the window; colours of windows are its own
    readonly property var win: frame
    readonly property bool dark: style === "default" ? scheme.mode !== "light" : frame?.dark ?? true
    readonly property bool dots: style === "nothing"

    // default: the palette Caelestia made from the wallpaper, or a grey one before there is any
    property var scheme: ({ mode: "dark", colours: {} })

    function tone(name: string, night: string, day: string): color {
        const found = root.scheme.colours[name];
        return found ? `#${found}` : root.dark ? night : day;
    }

    function choose(caelestia: color, dotted: color, windows: color): color {
        return root.style === "default" ? caelestia : root.dots ? dotted : windows;
    }

    function step(night: string, day: string): color {
        return root.dark ? night : day;
    }

    // bg surface raised border quiet muted fg: the palette chosen in Settings
    readonly property var ramp: dots && frame?.ramp ? frame.ramp.split(" ") : []

    function grey(index: int, night: string, day: string): color {
        return root.ramp[index] ?? root.step(night, day);
    }

    // --- Names of the kit, right in every style ---
    readonly property color base: choose(tone("surface", "#101417", "#f9f9fe"), grey(0, "#000000", "#e9e9e9"), step("#202020", "#f3f3f3"))
    readonly property color content: choose(tone("surfaceContainerLow", "#181c20", "#f3f3fa"), grey(1, "#0e0e0e", "#ffffff"), step("#272727", "#f9f9f9"))
    readonly property color line: choose(tone("outlineVariant", "#41484d", "#c1c7ce"), grey(3, "#262626", "#d0d0d0"), step("#1d1d1d", "#e5e5e5"))
    readonly property color text: choose(tone("onSurface", "#e0e3e8", "#181c20"), grey(6, "#f2f2f2", "#0b0b0b"), step("#ffffff", "#1a1a1a"))
    readonly property color dim: choose(tone("onSurfaceVariant", "#c1c7ce", "#41484d"), grey(5, "#8c8c8c", "#666666"), step("#c5c5c5", "#5f5f5f"))
    readonly property color off: choose(tone("outline", "#8b9198", "#71787e"), grey(4, "#5a5a5a", "#a6a6a6"), step("#787878", "#a0a0a0"))
    readonly property color hover: choose(Qt.alpha(root.text, 0.08), grey(2, "#1a1a1a", "#dedede"), step("#0fffffff", "#0a000000"))
    readonly property color pressed: choose(Qt.alpha(root.text, 0.12), grey(3, "#262626", "#d0d0d0"), step("#0affffff", "#06000000"))
    readonly property color menu: choose(tone("surfaceContainerHigh", "#262b2f", "#e6e8f1"), grey(1, "#0e0e0e", "#ffffff"), step("#2c2c2c", "#f9f9f9"))
    readonly property color stroke: choose(tone("outlineVariant", "#41484d", "#c1c7ce"), grey(3, "#262626", "#d0d0d0"), step("#454545", "#d0d0d0"))
    readonly property color control: choose(tone("surfaceContainerHighest", "#31363a", "#e0e2ec"), grey(2, "#1a1a1a", "#dedede"), step("#2d2d2d", "#fdfdfd"))
    readonly property color accentColor: choose(tone("primary", "#96cdf8", "#2a638a"), grey(6, "#f2f2f2", "#0b0b0b"), frame?.accentColor ?? "#4cc2ff")
    readonly property color accentInk: choose(tone("onPrimary", "#00344f", "#ffffff"), grey(0, "#000000", "#ffffff"), frame?.accentInk ?? "#000000")
    readonly property color bad: choose(tone("error", "#ffb4ab", "#ba1a1a"), "#d71921", step("#ff99a4", "#c42b1c"))
    readonly property color good: choose(tone("success", "#b5ccba", "#4f6354"), grey(6, "#f2f2f2", "#0b0b0b"), step("#6ccb5f", "#0f7b0f"))
    readonly property string font: style === "default" ? ["Google Sans Flex", "Google Sans", "Rubik"].find(f => Qt.fontFamilies().includes(f)) ?? "Noto Sans" : dots ? grotesk.status === FontLoader.Ready ? grotesk.name : "Noto Sans" : frame?.font ?? "Noto Sans"
    readonly property string monoFont: dots && spaceMono.status === FontLoader.Ready ? spaceMono.name : ["Cascadia Mono", "CaskaydiaCove Nerd Font", "Noto Sans Mono"].find(f => Qt.fontFamilies().includes(f)) ?? "monospace"

    // --- Only of nothing ---
    readonly property color red: "#d71921"
    readonly property color quiet: grey(4, "#4a4a4a", "#a6a6a6")
    readonly property int corner: dots ? 32 : 8
    readonly property color dotOff: grey(3, "#1c1c1c", "#d6d6d6")
    readonly property string dotFont: doto.status === FontLoader.Ready ? doto.name : monoFont
    readonly property string fontFolder: `file://${Quickshell.shellDir}/../../prototype/profiles/styles/nothing/fonts`

    visible: false

    FontLoader {
        id: doto

        source: root.dots ? `${root.fontFolder}/Doto[ROND,wght].ttf` : ""
    }

    FontLoader {
        id: grotesk

        source: root.dots ? `${root.fontFolder}/SpaceGrotesk-Medium.otf` : ""
    }

    FontLoader {
        id: spaceMono

        source: root.dots ? `${root.fontFolder}/SpaceMono-Regular.ttf` : ""
    }

    FileView {
        path: root.style === "default" ? `${Quickshell.env("XDG_STATE_HOME") || `${Quickshell.env("HOME")}/.local/state`}/caelestia/scheme.json` : ""
        blockLoading: true
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            try {
                const read = JSON.parse(text());
                if (read.colours)
                    root.scheme = read;
            } catch (e) {} // half written: the next change brings it
        }
    }
}
