// SPDX-License-Identifier: GPL-3.0-or-later
// The colours, shapes and letters of the three styles. A style of the user looks like the one it extends, or like default.
// windows: measured on upstream/win-ref/widgets-1.jpg and the style's own Looks.qml. nothing: its GlyphPalette.
import QtQuick

QtObject {
    id: root

    property var services: null
    property var palette: null

    readonly property string profile: String(root.services?.profile?.name ?? "")
    readonly property string style: /windows/.test(root.profile) ? "windows" : /nothing/.test(root.profile) ? "nothing" : "default"
    readonly property bool windows: root.style === "windows"
    readonly property bool nothing: root.style === "nothing"
    readonly property bool dark: root.style === "default" && root.palette?.surface ? root.palette.surface.hslLightness < 0.5 : root.services?.profile?.mode !== "light"
    readonly property color accentBase: root.services?.accent?.value || (root.nothing ? "#d71921" : "#0078d4")
    readonly property var p: root.palette?.surface ? root.palette : ({
        onSurface: root.dark ? "#cad3f5" : "#1c1b1f", onSurfaceVariant: root.dark ? "#a5adcb" : "#49454f", primary: root.dark ? "#8aadf4" : "#3b5ba9", onPrimary: root.dark ? "#181926" : "#ffffff",
        surface: root.dark ? "#181926" : "#fdfbff", surfaceContainer: root.dark ? "#24273a" : "#f0edf4", surfaceContainerHigh: root.dark ? "#2f334a" : "#e6e3ea",
        surfaceContainerHighest: root.dark ? "#3a3f59" : "#dcd9e0", outlineVariant: root.dark ? "#363a4f" : "#cac4d0", error: "#ed8796"
    })

    readonly property var ramp: root.nothing ? String(root.services?.accent?.ramp ?? "").split(" ") : []

    function pick(win: var, winLight: var, dots: var, dotsLight: var, own: var, step = -1): color {
        return root.windows ? (root.dark ? win : winLight) : root.nothing ? (root.ramp[step] || (root.dark ? dots : dotsLight)) : own;
    }

    function fade(c: color, alpha: real): color {
        return Qt.rgba(c.r, c.g, c.b, alpha);
    }

    readonly property color fg: root.pick("#ffffff", "#1a1a1a", "#f2f2f2", "#0b0b0b", root.p.onSurface, 6)
    readonly property color sub: root.pick("#c8c8c8", "#5c5c5c", "#8c8c8c", "#6e6e6e", root.p.onSurfaceVariant, 5)
    readonly property color accent: {
        if (root.style === "default")
            return root.p.primary;
        if (root.nothing)
            return root.accentBase;
        if (Qt.colorEqual(root.accentBase, "#0078d4"))
            return root.dark ? "#4cc2ff" : "#0067c0";
        return Qt.hsla(Math.max(0, root.accentBase.hslHue), root.accentBase.hslSaturation, root.dark ? Math.max(root.accentBase.hslLightness, 0.65) : Math.min(root.accentBase.hslLightness, 0.38), 1);
    }
    readonly property color accentInk: root.style === "default" ? root.p.onPrimary : 0.299 * root.accent.r + 0.587 * root.accent.g + 0.114 * root.accent.b > 0.5 ? "#000000" : "#ffffff"
    readonly property color card: root.pick("#2d2d2d", "#fbfbfb", "#0e0e0e", "#ffffff", root.p.surfaceContainer, 1)
    readonly property color cardLine: root.pick("#3a3a3a", "#e5e5e5", "#2a2a2a", "#d9d9d9", "transparent", 3)
    // A plate inside a card
    readonly property color tile: root.pick("#1f1f1f", "#f0f0f0", "#1a1a1a", "#f1f1f1", root.p.surfaceContainerHigh, 2)
    readonly property color hover: root.pick("#3d3d3d", "#e9e9e9", "#2a2a2a", "#e2e2e2", root.p.surfaceContainerHighest, 3)
    readonly property color line: root.pick("#434343", "#dcdcdc", "#2a2a2a", "#d9d9d9", root.p.outlineVariant, 3)
    readonly property color bad: root.pick("#ff99a4", "#c42b1c", "#d71921", "#d71921", root.p.error)
    // Behind a menu and a page that lies over the board
    readonly property color over: root.pick("#2c2c2c", "#f9f9f9", "#0e0e0e", "#ffffff", root.p.surfaceContainerHigh, 1)
    readonly property color board: root.pick("#202020", "#f3f3f3", "#000000", "#e9e9e9", root.p.surface, 0)

    readonly property int radius: root.windows ? 12 : root.nothing ? 24 : 20
    readonly property int tileRadius: root.windows ? 6 : 12
    readonly property int buttonRadius: root.windows ? 4 : 99
    readonly property int margin: 16
    readonly property int gap: 12
    readonly property int unit: 146
    readonly property int cardWidth: 300

    function heightOf(size: string): int {
        const rows = ({ small: 1, medium: 2, large: 3 })[size] ?? 2;
        return rows * root.unit + (rows - 1) * root.gap;
    }

    readonly property string font: root.windows ? (root.has("Selawik") ? "Selawik" : "Noto Sans") : root.nothing ? (root.has("Space Grotesk") ? "Space Grotesk" : "Space Mono") : (root.has("Rubik") ? "Rubik" : "sans-serif")
    readonly property string numbers: root.nothing && root.has("Doto") ? "Doto" : root.font
    readonly property int strong: root.nothing ? Font.Medium : Font.DemiBold
    readonly property int numberWeight: root.nothing ? Font.Black : root.windows ? Font.DemiBold : Font.Medium
    readonly property int px: 12
    property bool zoomed: false // some card is larger or smaller: letters that can be scaled
    // Titles in the style nothing are small capitals
    readonly property bool capitals: root.nothing

    // Bundled letters come with the shell and may load after us
    property var families: Qt.fontFamilies()

    function has(name: string): bool {
        return root.families.includes(name);
    }

    onStyleChanged: root.families = Qt.fontFamilies()

    readonly property int moving: Math.round(200 * Number(root.services?.system?.motionScale ?? 1))
    property var drawn: ({}) // which icons kit/fluent and kit/dots have
    readonly property string iconSet: root.windows ? "fluent" : root.nothing ? "dots" : ""
}
