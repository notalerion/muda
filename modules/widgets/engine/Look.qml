// SPDX-License-Identifier: GPL-3.0-or-later
// The look of the style in use (../../twins/kit/Look.qml) under the names of the widgets
import QtQuick
import "../../twins/kit" as Kit

QtObject {
    id: root

    property var services: null
    property var palette: null

    readonly property string profile: String(root.services?.profile?.name ?? "")
    readonly property bool windows: root.skin.borders
    readonly property bool nothing: root.skin.dots
    readonly property bool dark: root.skin.dark

    readonly property Kit.Look skin: Kit.Look {
        statePath: ""
        schemePath: ""
        shippedFolder: Qt.resolvedUrl("../../../prototype/profiles").toString().replace("file://", "")
        name: root.profile || "default"
        mode: root.services?.profile?.mode === "light" ? "light" : "dark"
        userAccent: String(root.services?.accent?.value ?? "")
        greys: String(root.services?.accent?.ramp ?? "")
        wallpaper: root.palette
        wallpaperDark: (root.palette?.surface?.hslLightness ?? 0) < 0.5
    }

    function fade(c: color, alpha: real): color {
        return Qt.rgba(c.r, c.g, c.b, alpha);
    }

    readonly property color fg: root.skin.text
    readonly property color sub: root.skin.dim
    readonly property color accent: root.skin.mark
    readonly property color accentInk: Qt.colorEqual(root.skin.mark, root.skin.accentColor) ? root.skin.accentInk : 0.299 * root.accent.r + 0.587 * root.accent.g + 0.114 * root.accent.b > 0.5 ? "#000000" : "#ffffff"
    readonly property color card: root.skin.card
    readonly property color cardLine: root.skin.cardLine
    readonly property color tile: root.skin.tile
    readonly property color hover: root.skin.cardHover
    readonly property color line: root.skin.stroke
    readonly property color bad: root.skin.bad
    readonly property color over: root.skin.menu
    readonly property color board: root.skin.base

    readonly property int radius: root.skin.shape.panel
    readonly property int tileRadius: root.skin.shape.tile
    readonly property int buttonRadius: root.skin.shape.button
    readonly property int margin: 16
    readonly property int gap: 12
    readonly property int unit: 146
    readonly property int cardWidth: 300

    function heightOf(size: string): int {
        const rows = ({ small: 1, medium: 2, large: 3 })[size] ?? 2;
        return rows * root.unit + (rows - 1) * root.gap;
    }

    readonly property string font: root.skin.cardFont
    readonly property string numbers: root.nothing ? root.skin.dotFont : root.font
    readonly property int strong: root.nothing ? Font.Medium : Font.DemiBold
    readonly property int numberWeight: root.nothing ? Font.Black : root.windows ? Font.DemiBold : Font.Medium
    readonly property int px: 12
    property bool zoomed: false // some card is larger or smaller: letters that can be scaled
    // Titles in the style nothing are small capitals
    readonly property bool capitals: root.nothing

    readonly property int moving: root.time(200)

    function time(ms: real): int {
        return Math.round(ms * Number(root.services?.system?.motionScale ?? 1));
    }
    property var drawn: ({}) // which icons kit/fluent and kit/dots have
    readonly property string iconSet: root.skin.icons
}
