// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

// The kind of lock of a network, as buttons
Column {
    id: root

    property var page: null
    property string value: "wpa-psk"

    spacing: 6

    Label {
        page: root.page
        text: root.page?.tr("Security type") ?? ""
    }
    Row {
        spacing: 8

        Repeater {
            model: [["", "Open"], ["wpa-psk", "WPA2"], ["sae", "WPA3"], ["wpa-eap", "Enterprise"]]

            PushButton {
                required property var modelData

                page: root.page
                primary: root.value === modelData[0]
                text: root.page?.tr(modelData[1]) ?? ""
                onClicked: root.value = modelData[0]
            }
        }
    }
}
