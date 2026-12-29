// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import Caelestia.Scheme

// A button for what cannot be undone: the first press asks, the second one does it
RowButton {
    id: root

    property string action
    property string question
    property bool sure: false

    signal confirmed

    icon: "delete"
    text: root.sure ? root.question : root.action
    iconLabel.color: Colours.palette.error
    label.color: root.sure ? Colours.palette.error : Colours.palette.onSurface
    onClicked: {
        if (root.sure)
            root.confirmed();
        root.sure = !root.sure;
    }

    readonly property Timer forget: Timer {
        running: root.sure
        interval: 6000
        onTriggered: root.sure = false
    }
}
