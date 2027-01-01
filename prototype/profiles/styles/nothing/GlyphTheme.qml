// SPDX-License-Identifier: GPL-3.0-or-later
// From: upstream/glyph-rice/config/quickshell/glyph/Theme.qml: black, white, the greys between and one red
import QtQuick
import qs.pieces

QtObject {
    id: root

    property var tokens: ({})
    property var services: null

    readonly property QtObject fonts: GlyphFontStore
    readonly property bool light: {
        const mode = String(root.services?.profile?.mode ?? "");
        return (mode === "light" || mode === "dark" ? mode : String(root.tokens?.mode ?? "dark")) === "light";
    }
    readonly property string ground: String(root.tokens?.bg ?? "")
    readonly property bool tokensMatchMode: root.ground !== "" && (root.brightness(root.ground) >= 0.5) === root.light

    readonly property color accent: root.tokens?.accent ?? root.fg
    readonly property color danger: root.light ? "#c4141c" : "#ec3b44"
    readonly property color bg: root.own("bg", "#000000", "#e9e9e9")
    readonly property color s1: root.tinted(root.own("surface", "#0e0e0e", "#ffffff"))
    readonly property color s2: root.tinted(root.own("raised", "#1a1a1a", "#f1f1f1"))
    readonly property color s3: root.tinted(root.own("border", "#2a2a2a", "#d9d9d9"))
    readonly property color mute: root.tinted(root.own("quiet", "#4a4a4a", "#b8b8b8"))
    readonly property color grey: root.own("muted", "#8c8c8c", "#666666")
    readonly property color fg: root.own("fg", "#f2f2f2", "#0b0b0b")
    readonly property color ink: root.light ? root.s1 : root.bg

    function brightness(colour: color): real {
        return 0.2126 * colour.r + 0.7152 * colour.g + 0.0722 * colour.b;
    }

    function own(token: string, dark: color, light: color): color {
        return (root.tokensMatchMode ? root.tokens[token] : undefined) ?? (root.light ? light : dark);
    }

    function tinted(colour: color): color {
        return Tint.tinted(colour, root.accent, Number(root.tokens?.tint ?? 0));
    }

    function fade(colour: color, alpha: real): color {
        return Qt.rgba(colour.r, colour.g, colour.b, Math.max(0, Math.min(1, alpha)));
    }

    Component.onCompleted: GlyphFontStore.retain()
}
