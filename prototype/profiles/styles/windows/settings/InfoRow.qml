// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.pieces
import ".." as Style
import "pages"

FluentRow {
    id: root

    readonly property bool head: Boolean(root.control?.head)

    implicitHeight: root.head ? 104 : root.usualHeight
    titleSize: root.head ? 20 : 14
    titleWeight: root.head ? Font.DemiBold : Font.Normal
    leading: root.head && root.control.picture !== "" ? large : root.control?.hasCustomLeading ? root.control.leadingComponent : null
    place: [
        Text {
            Layout.maximumWidth: Math.round(root.width * 0.48)
            horizontalAlignment: Text.AlignRight
            text: String(root.control?.value ?? "")
            textFormat: Text.PlainText
            visible: text !== ""
            color: root.subfgColor
            font.family: root.fontFamily
            font.pixelSize: Style.Looks.text(14)
            elide: Text.ElideRight
        },
        Repeater {
            model: KeyedRows {
                objectProp: "text"
                rows: root.control?.actions ?? []
            }

            PushButton {
                required property var modelData

                Layout.leftMargin: -12
                page: root
                primary: Boolean(modelData.main)
                enabled: !modelData.off
                text: modelData.text
                onClicked: modelData.run()
            }
        }
    ]

    Component {
        id: large

        Item {
            implicitWidth: 64
            implicitHeight: 64

            Image {
                anchors.fill: parent
                source: root.control.picture
                sourceSize: Qt.size(128, 128)
                asynchronous: root.control.picture.startsWith("file:")
                fillMode: Image.PreserveAspectFit
                opacity: root.control.dim ? 0.4 : 1
            }
        }
    }

    LevelBar {
        x: 58
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 6
        width: root.width - 130
        height: thick
        visible: Number(root.control?.level ?? -1) >= 0
        thick: 3
        kit: root.kit
        control: root.control
    }
}
