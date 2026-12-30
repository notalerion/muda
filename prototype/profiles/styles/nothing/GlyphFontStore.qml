// SPDX-License-Identifier: GPL-3.0-or-later
// Shared reference-counted FontLoader store for the Nothing style.
// Ensures bundled SIL OFL 1.1 fonts are loaded once while Nothing items exist, and unloaded when inactive.
pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell

QtObject {
    id: root

    property int users: 0
    readonly property bool active: root.users > 0

    function retain(): void {
        root.users += 1;
    }

    function release(): void {
        root.users = Math.max(0, root.users - 1);
    }

    readonly property LazyLoader dotoLoader: LazyLoader {
        active: root.active

        FontLoader {
            source: Qt.resolvedUrl("fonts/Doto[ROND,wght].ttf")
        }
    }

    readonly property LazyLoader groteskRegularLoader: LazyLoader {
        active: root.active

        FontLoader {
            source: Qt.resolvedUrl("fonts/SpaceGrotesk-Regular.otf")
        }
    }

    readonly property LazyLoader groteskMediumLoader: LazyLoader {
        active: root.active

        FontLoader {
            source: Qt.resolvedUrl("fonts/SpaceGrotesk-Medium.otf")
        }
    }

    readonly property LazyLoader monoRegularLoader: LazyLoader {
        active: root.active

        FontLoader {
            source: Qt.resolvedUrl("fonts/SpaceMono-Regular.ttf")
        }
    }

    readonly property LazyLoader groteskLightLoader: LazyLoader {
        active: root.active

        FontLoader {
            source: Qt.resolvedUrl("fonts/SpaceGrotesk-Light.otf")
        }
    }

    readonly property LazyLoader groteskSemiBoldLoader: LazyLoader {
        active: root.active

        FontLoader {
            source: Qt.resolvedUrl("fonts/SpaceGrotesk-SemiBold.otf")
        }
    }

    readonly property LazyLoader iconsLoader: LazyLoader {
        active: root.active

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
