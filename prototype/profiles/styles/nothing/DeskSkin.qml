// SPDX-License-Identifier: GPL-3.0-or-later
// The icons of the desktop, their menu and questions in the nothing look
import qs.pieces.desktop

DesktopSkin {
    id: skin

    property var tokens: null
    property var services: null
    readonly property GlyphFonts fonts: GlyphFonts {}
    readonly property GlyphPalette pal: GlyphPalette {
        tokens: skin.tokens
        services: skin.services
    }

    font: skin.fonts.mono
    capitals: true
    accent: skin.pal.accent
    fg: skin.pal.fg
    soft: skin.pal.grey
    radius: 20
    plateRadius: 12
    tileRadius: 14
    name: skin.pal.light ? skin.pal.fg : "#ffffff"
    nameShadow: skin.pal.light ? "transparent" : "#cc000000"
    badge: skin.pal.s1
    badgeBorder: skin.pal.s3
    arrow: skin.pal.fg
    pane: skin.pal.s1
    border: skin.pal.s3
}
