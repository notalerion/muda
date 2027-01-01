// SPDX-License-Identifier: GPL-3.0-or-later
// What is shown for `interval` and goes by itself
// From: ../profiles/services/magnifier.qml
import QtQuick

Timer {
    id: root

    property var none: ""
    property var shown: root.none

    function show(what: var): void {
        root.shown = what;
        root.restart();
    }

    onTriggered: root.shown = root.none
}
