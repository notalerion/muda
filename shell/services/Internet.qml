// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at services/Saver.qml and Reserve.qml of this tree, one answer that others read before they act
// What Muda may ask the internet for by itself. A press asks anyway. What each one asks: shell/profiles/services/internet.qml
pragma Singleton

import QtQuick
import Quickshell
import Caelestia.Config
import qs.utils

Singleton {
    id: root

    readonly property bool quiet: kept.values.quiet
    readonly property bool weather: root.may("weather")
    readonly property alias chosen: kept.values
    readonly property bool undecided: kept.settled && firstStart.settled && kept.stored.weather === undefined

    function may(id: string): bool {
        return kept.settled && !root.quiet && kept.values[id] === true;
    }

    function choose(id: string, on: bool): void {
        kept.change({ [id]: on });
    }

    onUndecidedChanged: Qt.callLater(root.decide)

    function decide(): void {
        if (root.undecided)
            root.choose("weather", firstStart.stored.done === true || GlobalConfig.services.weatherLocation !== "");
    }

    Kept {
        id: kept

        name: "internet"
        standards: ({ quiet: false, weather: false, words: true, covers: true, widgets: true, checkWas: false })
    }

    Kept {
        id: firstStart

        name: "first-start"
    }
}
