// SPDX-License-Identifier: GPL-3.0-or-later
// From: Network.qml and Bluetooth.qml beside this, where it stood twice
import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import qs.components
import qs.components.controls

RowLayout {
    id: root

    property alias text: label.text
    property alias checked: toggle.checked
    property alias disabled: toggle.disabled

    signal toggled(on: bool)

    Layout.fillWidth: true
    Layout.rightMargin: Tokens.padding.extraSmall
    spacing: Tokens.spacing.medium

    StyledText {
        id: label

        Layout.fillWidth: true
    }

    StyledSwitch {
        id: toggle

        onToggled: root.toggled(checked)
    }
}
