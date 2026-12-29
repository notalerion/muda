// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

// A colour inside an Expander: some to click and a field for any other. "" is the usual one, if allowed
InnerRow {
    id: root

    property string value: ""
    property bool usual: false
    property var colors: ["#000000", "#202020", "#ffffff", "#0078d4", "#744da9", "#107c10"]

    signal picked(value: string)

    Row {
        anchors.right: parent.right
        anchors.rightMargin: 16
        anchors.verticalCenter: parent.verticalCenter
        spacing: 6

        Repeater {
            model: root.colors

            Rectangle {
                id: swatch

                required property string modelData

                anchors.verticalCenter: parent?.verticalCenter
                width: 22
                height: 22
                radius: 4
                color: swatch.modelData
                border.width: swatch.modelData === root.value.toLowerCase() ? 2 : 1
                border.color: (swatch.modelData === root.value.toLowerCase() ? root.page?.kit?.accent : root.page?.kit?.inputBorder) ?? "#4cc2ff"

                MouseArea {
                    anchors.fill: parent
                    onClicked: root.picked(swatch.modelData)
                }
            }
        }
        TextBox {
            id: hex

            readonly property bool valid: /^#[0-9a-f]{6}$/i.test(hex.text) || (root.usual && hex.text === "")

            anchors.verticalCenter: parent.verticalCenter
            page: root.page
            width: 100
            text: root.value
            hint: root.usual ? root.page?.tr("Accent") ?? "" : "#000000"
            wrong: !hex.valid
            onAccepted: {
                if (hex.valid)
                    root.picked(hex.text.toLowerCase());
            }

            Connections {
                target: root

                function onValueChanged(): void {
                    hex.text = root.value;
                }
            }
        }
    }
}
