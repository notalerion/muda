// SPDX-License-Identifier: GPL-3.0-or-later
// The bundled SIL OFL 1.1 fonts of the Nothing style: loaded when the first item asks and then kept.
pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell

Singleton {
    id: root

    property bool asked: false

    readonly property string mono: spaceMono.name || "Space Mono"
    readonly property string dot: doto.name || root.mono
    readonly property string ui: medium.name || regular.name || "Space Grotesk"
    readonly property string icons: signs.name || "JetBrainsMono Nerd Font"

    function retain(): void {
        root.asked = true;
    }

    component Face: LazyLoader {
        id: face

        required property string file
        readonly property string name: face.item?.status === FontLoader.Ready ? face.item.name : ""

        active: root.asked

        FontLoader {
            source: Qt.resolvedUrl(`fonts/${face.file}`)
        }
    }

    Face {
        id: doto

        file: "Doto[ROND,wght].ttf"
    }
    Face {
        id: medium

        file: "SpaceGrotesk-Medium.otf"
    }
    Face {
        id: regular

        file: "SpaceGrotesk-Regular.otf"
    }
    Face {
        file: "SpaceGrotesk-Light.otf"
    }
    Face {
        file: "SpaceGrotesk-SemiBold.otf"
    }
    Face {
        id: spaceMono

        file: "SpaceMono-Regular.ttf"
    }
    Face {
        id: signs

        file: "GlyphIcons.ttf"
    }
}
