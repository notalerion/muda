// SPDX-License-Identifier: GPL-3.0-or-later
// Desktop icons in the nothing look. What they do: shell/pieces/desktop.
pragma ComponentBehavior: Bound

import QtQuick
import "../../../styles/nothing"
import "../../../styles/nothing/glyph" as Glyph
import qs.pieces.desktop

DesktopIcons {
    id: root

    readonly property Glyph.Skin glyphs: Glyph.Skin {
        tokens: root.tokens
        services: root.services
    }
    readonly property GlyphFonts fonts: GlyphFonts {}
    readonly property GlyphPalette pal: GlyphPalette {
        tokens: root.tokens
        services: root.services
    }

    readonly property string picture: String(root.services?.wallpaper?.forScreen?.(root.screenName) ?? "")
    readonly property bool dotted: root.picture !== "" && root.services?.taskbar?.get("wallLook") !== "color"
        && !root.services.wallpaper.isShipped(root.picture)

    readonly property Component wall: Component {
        Glyph.Wall {
            path: root.services.wallpaper.stillOf(root.picture)
        }
    }
    readonly property Component tone: Component {
        Glyph.Tone {}
    }
    readonly property bool covering: root.committed && root.dotted

    onCoveringChanged: root.services?.wallpaper?.cover?.(root.screenName, root.covering ? root.wall : null)
    Component.onDestruction: root.services?.wallpaper?.cover?.(root.screenName, null)

    skin: DesktopSkin {
        font: root.fonts.mono
        capitals: true
        accent: root.pal.accent
        fg: root.pal.fg
        soft: root.pal.grey
        radius: 20
        plateRadius: 12
        tileRadius: 14
        name: root.pal.light ? root.pal.fg : "#ffffff"
        nameShadow: root.pal.light ? "transparent" : "#cc000000"
        badge: root.pal.s1
        badgeBorder: root.pal.s3
        arrow: root.pal.fg
        picture: root.tone
        pane: root.pal.s1
        border: root.pal.s3
    }
}
