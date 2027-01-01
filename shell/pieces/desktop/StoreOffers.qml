// SPDX-License-Identifier: GPL-3.0-or-later
// Up to three programs of the Store as rows: picture, name, what it is, size. A press leads to its page there.
// From: the rows of AppChooser.qml
pragma ComponentBehavior: Bound

import QtQuick

Column {
    id: root

    required property DesktopSkin skin
    required property var services
    property var apps: []

    signal taken(app: var)

    function sizeText(bytes: real): string {
        return bytes > 0 ? Qt.locale().formattedDataSize(bytes, 0, Locale.DataSizeTraditionalFormat) : "";
    }

    spacing: 4

    Repeater {
        model: root.apps

        Rectangle {
            id: row

            required property var modelData
            required property int index

            width: root.width
            height: 56
            radius: root.skin.plateRadius
            color: mouse.containsMouse || row.activeFocus ? root.skin.chosen : root.skin.plate
            border.width: row.activeFocus ? 2 : 0
            border.color: root.skin.accent
            activeFocusOnTab: true
            Component.onCompleted: {
                if (row.index === 0)
                    Qt.callLater(() => row.forceActiveFocus());
            }
            Keys.onUpPressed: row.nextItemInFocusChain(false).forceActiveFocus(Qt.BacktabFocusReason)
            Keys.onDownPressed: row.nextItemInFocusChain(true).forceActiveFocus(Qt.TabFocusReason)
            Keys.onReturnPressed: event => row.take(event)
            Keys.onEnterPressed: event => row.take(event)
            Keys.onSpacePressed: event => row.take(event)

            function take(event: var): void {
                if (!event.isAutoRepeat)
                    root.taken(row.modelData);
            }

            Image {
                x: 12
                anchors.verticalCenter: parent.verticalCenter
                width: 32
                height: 32
                sourceSize: Qt.size(64, 64)
                source: String(row.modelData.icon).startsWith("/") ? `file://${row.modelData.icon}` : String(root.services?.apps?.iconFor(row.modelData.icon || row.modelData.key) ?? "")
                fillMode: Image.PreserveAspectFit
            }

            Column {
                anchors.verticalCenter: parent.verticalCenter
                x: 56
                width: size.x - 64

                Text {
                    width: parent.width
                    text: row.modelData.name
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    font.family: root.skin.font
                    font.pixelSize: 14
                    color: root.skin.fg
                }

                Text {
                    width: parent.width
                    text: row.modelData.summary
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    font.family: root.skin.font
                    font.pixelSize: 12
                    color: root.skin.soft
                }
            }

            Text {
                id: size

                anchors.verticalCenter: parent.verticalCenter
                x: parent.width - width - 12
                text: root.sizeText(row.modelData.size ?? 0)
                textFormat: Text.PlainText
                font.family: root.skin.font
                font.pixelSize: 12
                color: root.skin.soft
            }

            MouseArea {
                id: mouse

                anchors.fill: parent
                hoverEnabled: true
                onClicked: root.taken(row.modelData)
            }
        }
    }
}
