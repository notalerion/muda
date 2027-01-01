// SPDX-License-Identifier: GPL-3.0-or-later
// The widgets: modules/widgets does the work, for every style. Without that folder there are none and `engine` is null.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Caelestia.Scheme
import Caelestia.Services
import qs.services
import qs.utils

Scope {
    id: root

    required property var services
    readonly property var palette: Colours.palette
    readonly property bool locked: SessionManager.locked
    // Energy saver: the ones on the desktop stand still; glances: and are drawn once a minute
    readonly property bool still: Saver.on
    readonly property bool glances: !Reserve.on

    readonly property string folder: `file://${Paths.modules}/widgets`
    readonly property var engine: loader.item
    // The cards, to put into the panel of a style: { engine, live, screen, most, room }
    readonly property string board: root.engine ? `${root.folder}/engine/Board.qml` : ""

    // A board is open or a widget lies on the desktop: Caelestia's own look has the services asleep otherwise
    readonly property bool wanted: root.engine?.wanted ?? false

    // After the PC slept: alarms and timers of meanwhile
    function resumed(): void {
        root.engine?.alarms.look();
    }

    Loader {
        id: loader

        Component.onCompleted: loader.setSource(`${root.folder}/engine/Engine.qml`, { services: root.services, palette: root.palette })
        onLoaded: {
            item.palette = Qt.binding(() => root.palette);
            item.locked = Qt.binding(() => root.locked);
            item.still = Qt.binding(() => root.still);
            item.glances = Qt.binding(() => root.glances);
        }
    }
}
