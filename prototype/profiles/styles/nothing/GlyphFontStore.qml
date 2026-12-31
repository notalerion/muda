// SPDX-License-Identifier: GPL-3.0-or-later
// The bundled SIL OFL 1.1 fonts of the Nothing style: loaded when the first item asks and then kept.
pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell

QtObject {
    id: root

    property bool asked: false

    function retain(): void {
        root.asked = true;
    }

    readonly property LazyLoader dotoLoader: LazyLoader {
        active: root.asked

        FontLoader {
            source: Qt.resolvedUrl("fonts/Doto[ROND,wght].ttf")
        }
    }

    readonly property LazyLoader groteskRegularLoader: LazyLoader {
        active: root.asked

        FontLoader {
            source: Qt.resolvedUrl("fonts/SpaceGrotesk-Regular.otf")
        }
    }

    readonly property LazyLoader groteskMediumLoader: LazyLoader {
        active: root.asked

        FontLoader {
            source: Qt.resolvedUrl("fonts/SpaceGrotesk-Medium.otf")
        }
    }

    readonly property LazyLoader monoRegularLoader: LazyLoader {
        active: root.asked

        FontLoader {
            source: Qt.resolvedUrl("fonts/SpaceMono-Regular.ttf")
        }
    }

    readonly property LazyLoader groteskLightLoader: LazyLoader {
        active: root.asked

        FontLoader {
            source: Qt.resolvedUrl("fonts/SpaceGrotesk-Light.otf")
        }
    }

    readonly property LazyLoader groteskSemiBoldLoader: LazyLoader {
        active: root.asked

        FontLoader {
            source: Qt.resolvedUrl("fonts/SpaceGrotesk-SemiBold.otf")
        }
    }

    readonly property LazyLoader iconsLoader: LazyLoader {
        active: root.asked

        FontLoader {
            source: Qt.resolvedUrl("fonts/GlyphIcons.ttf")
        }
    }

    readonly property string dot: dotoLoader.item?.status === FontLoader.Ready
        ? dotoLoader.item.name
        : (monoRegularLoader.item?.status === FontLoader.Ready ? monoRegularLoader.item.name : "Space Mono")

    readonly property string ui: groteskMediumLoader.item?.status === FontLoader.Ready
        ? groteskMediumLoader.item.name
        : (groteskRegularLoader.item?.status === FontLoader.Ready ? groteskRegularLoader.item.name : "Space Grotesk")

    readonly property string mono: monoRegularLoader.item?.status === FontLoader.Ready
        ? monoRegularLoader.item.name
        : "Space Mono"

    readonly property string icons: iconsLoader.item?.status === FontLoader.Ready ? iconsLoader.item.name : "JetBrainsMono Nerd Font"
}
