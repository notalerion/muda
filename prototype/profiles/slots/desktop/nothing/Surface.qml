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

    skin: DeskSkin {
        tokens: root.tokens
        services: root.services
        picture: root.tone
    }
}
