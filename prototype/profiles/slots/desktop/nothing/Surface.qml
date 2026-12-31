// SPDX-License-Identifier: GPL-3.0-or-later
// Desktop icons in the nothing look. What they do is the engine in ../windows, shared by all styles.
pragma ComponentBehavior: Bound

import QtQuick
import "../../../styles/nothing"
import "../../../styles/nothing/glyph" as Glyph
import "../windows" as Engine

Engine.Surface {
    id: root

    readonly property Glyph.Skin skin: Glyph.Skin {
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

    tileSkin: ({ font: root.fonts.mono, capitals: true, radius: 14, mark: root.pal.accent, ink: root.pal.light ? root.pal.fg : undefined, plate: root.pal.s1, line: root.pal.s3, arrow: root.pal.fg, picture: root.tone })
    menuSkin: ({
        pane: root.pal.s1, border: root.pal.s3, fg: root.pal.fg, hint: root.pal.grey, line: root.pal.s3, plate: root.pal.s3,
        accent: root.pal.accent, radius: 20, plateRadius: 12, rowHeight: 34, font: root.fonts.mono, capitals: true
    })
}
