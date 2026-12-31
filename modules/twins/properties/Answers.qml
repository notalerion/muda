// SPDX-License-Identifier: GPL-3.0-or-later
// OK, Cancel and Apply of a classic dialog
// New: properties.qml and system.qml each had it
import QtQuick

Row {
    id: root

    required property var ui
    property bool busy: false

    anchors.right: parent.right
    anchors.rightMargin: 7
    anchors.bottom: parent.bottom
    anchors.bottomMargin: 8
    spacing: 6

    PushButton {
        ui: root.ui
        first: true
        text: root.ui.tr("OK")
        onClicked: root.ui.save(true)
    }

    PushButton {
        ui: root.ui
        text: root.ui.tr("Cancel")
        onClicked: Qt.quit()
    }

    PushButton {
        ui: root.ui
        enabled: root.ui.dirty && !root.busy
        text: root.ui.tr("Apply")
        onClicked: root.ui.save(false)
    }
}
