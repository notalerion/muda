// SPDX-License-Identifier: GPL-3.0-or-later
// Desktop icons in the nothing look. What they do is the engine in ../windows, shared by all styles.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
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

    readonly property LazyLoader wall: LazyLoader {
        active: root.committed && root.dotted

        component: PanelWindow {
            screen: root.screen
            anchors { left: true; right: true; top: true; bottom: true }
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            mask: Region {}
            WlrLayershell.layer: WlrLayer.Background
            WlrLayershell.namespace: "muda-wallpaper-dots"

            Glyph.Wall {
                anchors.fill: parent
                path: root.services.wallpaper.stillOf(root.picture)
            }
        }
    }

    tileSkin: ({ font: root.fonts.mono, capitals: true, radius: 14, mark: root.pal.accent, ink: root.pal.light ? root.pal.fg : undefined, plate: root.pal.s1, line: root.pal.s3, arrow: root.pal.fg })
    menuSkin: ({
        pane: root.pal.s1, border: root.pal.s3, fg: root.pal.fg, hint: root.pal.grey, line: root.pal.s3, plate: root.pal.s3,
        accent: root.pal.accent, radius: 20, plateRadius: 12, rowHeight: 34, font: root.fonts.mono, capitals: true
    })
}
