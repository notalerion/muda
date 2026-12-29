// SPDX-License-Identifier: GPL-3.0-or-later
// Shared reference-counted FontLoader store for the Nothing style.
// Ensures bundled SIL OFL 1.1 fonts are loaded once while Nothing items exist, and unloaded when inactive.
pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick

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

    readonly property FontLoader dotoLoader: FontLoader {
        source: root.active ? Qt.resolvedUrl("fonts/Doto[ROND,wght].ttf") : ""
    }

    readonly property FontLoader groteskRegularLoader: FontLoader {
        source: root.active ? Qt.resolvedUrl("fonts/SpaceGrotesk-Regular.otf") : ""
    }

    readonly property FontLoader groteskMediumLoader: FontLoader {
        source: root.active ? Qt.resolvedUrl("fonts/SpaceGrotesk-Medium.otf") : ""
    }

    readonly property FontLoader monoRegularLoader: FontLoader {
        source: root.active ? Qt.resolvedUrl("fonts/SpaceMono-Regular.ttf") : ""
    }

    readonly property string dot: root.active && dotoLoader.status === FontLoader.Ready
        ? dotoLoader.name
        : (root.active && monoRegularLoader.status === FontLoader.Ready ? monoRegularLoader.name : "Space Mono")

    readonly property string ui: root.active && groteskMediumLoader.status === FontLoader.Ready
        ? groteskMediumLoader.name
        : (root.active && groteskRegularLoader.status === FontLoader.Ready ? groteskRegularLoader.name : "Space Grotesk")

    readonly property string mono: root.active && monoRegularLoader.status === FontLoader.Ready
        ? monoRegularLoader.name
        : "Space Mono"
}
