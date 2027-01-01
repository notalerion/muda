// SPDX-License-Identifier: GPL-3.0-or-later
// From: AudioPopout.qml, Awake.qml and Phone.qml beside this, where it stood six times
// Buttons of which one holds. choices: [{ text, value }]
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import qs.components.controls

Flow {
    id: root

    property var choices: []
    property var chosen
    property real buttonPadding: Tokens.padding.small

    signal picked(value: var)

    Layout.fillWidth: true
    spacing: Tokens.spacing.small

    Repeater {
        model: root.choices

        TextButton {
            required property var modelData

            type: TextButton.Tonal
            verticalPadding: root.buttonPadding
            checked: modelData.value === root.chosen
            text: modelData.text
            onClicked: root.picked(modelData.value)
        }
    }
}
