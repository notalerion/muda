// SPDX-License-Identifier: GPL-3.0-or-later
// Mode-reactive wrapper around GlyphPalette that tracks services.profile.mode
// and avoids dark-token bleed when switching the nothing profile to light mode.
pragma ComponentBehavior: Bound

import QtQuick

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

    function colorLuma(hexOrColor: var): real {
        const c = Qt.color(String(hexOrColor ?? "#000000"));
        return 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b;
    }

    readonly property bool tokensMatchMode: {
        const rawBg = root.tokens?.bg;
        if (rawBg === undefined || rawBg === null || String(rawBg) === "")
            return false;
        const luma = root.colorLuma(rawBg);
        return root.light ? (luma >= 0.5) : (luma < 0.5);
    }

    readonly property var effectiveTokens: {
        const base = root.tokens ?? ({});
        if (root.tokensMatchMode) {
            return {
                mode: root.light ? "light" : "dark",
                bg: base.bg,
                surface: base.surface,
                raised: base.raised,
                fg: base.fg,
                muted: base.muted,
                border: base.border,
                quiet: base.quiet,
                tint: base.tint,
                accent: base.accent ?? "#d71921"
            };
        }
        return {
            mode: root.light ? "light" : "dark",
            tint: base.tint,
            accent: base.accent ?? "#d71921"
        };
    }

    readonly property GlyphPalette pal: GlyphPalette {
        tokens: root.effectiveTokens
    }

    readonly property GlyphFonts fonts: GlyphFonts {}

    readonly property color bg: pal.bg
    readonly property color s1: pal.s1
    readonly property color s2: pal.s2
    readonly property color s3: pal.s3
    readonly property color mute: pal.mute
    readonly property color grey: pal.grey
    readonly property color fg: pal.fg
    readonly property color ink: pal.ink
    readonly property color accent: pal.accent
    readonly property color danger: pal.danger
    readonly property int glideMs: pal.glideMs

    function fade(c: color, alpha: real): color {
        return pal.fade(c, alpha);
    }
}
