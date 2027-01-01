// SPDX-License-Identifier: GPL-3.0-or-later
// From: VolumeControl.qml, KeepAwakeControl.qml and SecurityControl.qml beside this, where it stood six times
// model: [{ text, value }]
pragma ComponentBehavior: Bound

import QtQuick
import "../../../styles/windows"

Repeater {
    id: root

    property var chosen

    signal picked(value: var)

    delegate: WChoiceButton {
        required property var modelData

        enabled: root.enabled
        text: modelData.text
        checked: modelData.value === root.chosen
        onClicked: root.picked(modelData.value)
    }
}
