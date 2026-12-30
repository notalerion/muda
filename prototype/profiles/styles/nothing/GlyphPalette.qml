// SPDX-License-Identifier: GPL-3.0-or-later
// Visual palette adapted from glyph-rice (GPL-3.0), rewritten for muda tokens.
pragma ComponentBehavior: Bound

import QtQuick
import "../windows/Tint.js" as Tint

QtObject {
    id: root

    property var tokens: ({})
    property var services: null

    readonly property bool light: {
        const svcMode = String(root.services?.profile?.mode ?? "");
        if (svcMode === "light" || svcMode === "dark")
            return svcMode === "light";
        return String(root.tokens?.mode ?? "dark") === "light";
    }

    readonly property bool tokensMatchMode: {
        const rawBg = root.tokens?.bg;
        if (rawBg === undefined || rawBg === null || String(rawBg) === "")
            return false;
        const c = Qt.color(String(rawBg));
        const luma = 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b;
        return root.light ? (luma >= 0.5) : (luma < 0.5);
    }

    // 7-step monochrome ramp (black, white and one red accent)
    readonly property color bg: root.tokensMatchMode ? root.tokens.bg : (root.light ? "#e9e9e9" : "#000000")
    // "Tint": plates and lines go towards the accent; black stays black
    function tinted(colour: color): color {
        return Tint.tinted(colour, root.accent, Number(root.tokens?.tint ?? 0));
    }
    readonly property color s1: root.tinted((root.tokensMatchMode && root.tokens?.surface !== undefined)
        ? root.tokens.surface
        : (root.light ? "#ffffff" : "#0e0e0e"))
    readonly property color s2: root.tinted(root.tokensMatchMode && root.tokens?.raised !== undefined ? root.tokens.raised : root.light ? "#f1f1f1" : "#1a1a1a")
    readonly property color s3: root.tinted((root.tokensMatchMode && root.tokens?.border !== undefined)
        ? root.tokens.border
        : (root.light ? "#d9d9d9" : "#2a2a2a"))
    readonly property color mute: root.tinted(root.tokensMatchMode && root.tokens?.quiet !== undefined ? root.tokens.quiet : root.light ? "#b8b8b8" : "#4a4a4a")
    readonly property color grey: (root.tokensMatchMode && root.tokens?.muted !== undefined)
        ? root.tokens.muted
        : (root.light ? "#666666" : "#8c8c8c")
    readonly property color fg: (root.tokensMatchMode && root.tokens?.fg !== undefined)
        ? root.tokens.fg
        : (root.light ? "#0b0b0b" : "#f2f2f2")
    readonly property color ink: root.light ? root.s1 : root.bg

    // Nothing signature red: used sparingly for one live focus/indicator per screen and errors
    readonly property color accent: root.tokens?.accent ?? "#d71921"
    readonly property color danger: "#d71921"

    readonly property int glideMs: Motion.glide

    function fade(c: color, alpha: real): color {
        return Qt.rgba(c.r, c.g, c.b, Math.max(0, Math.min(1, alpha)));
    }
}
