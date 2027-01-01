// SPDX-License-Identifier: GPL-3.0-or-later
// How dark and how warm the finished picture of each screen is. The graphics card does it: not in screenshots and
// recordings, over films and games too, and gone when the shell ends.
// New: see shell/plugin/src/Caelestia/Display/colourmatrix.hpp
pragma Singleton

import QtQuick
import Quickshell
import qs.services
import qs.utils

Singleton {
    id: root

    // Name of the screen to its light, 0 to 1 (Brightness.qml)
    property var levels: ({})
    // Kelvin, 0: as it is
    property int warmth: 0
    readonly property bool there: matrix.item !== null && !matrix.item.refused
    readonly property bool darkens: root.there && Object.values(root.levels).some(level => level < 1)

    onDarkensChanged: {
        root.keepFilmsDark();
        Sent.hold("films-dark", root.darkens ? root.keepFilmsDark : null);
    }

    // Hyprland leaves films and games in full screen as they are where they bring their own colours:
    // https://github.com/hyprwm/Hyprland/blob/v0.57.2/src/render/Renderer.cpp#L2678
    function keepFilmsDark(): void {
        Hypr.extras.message(`eval hl.config({ render = { non_shader_cm_interop = ${root.darkens ? 1 : 2} } })`);
    }

    LazyLoader {
        id: matrix

        active: true
        source: Qt.resolvedUrl("ScreenMatrix.qml")
    }
}
