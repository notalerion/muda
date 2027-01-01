// SPDX-License-Identifier: GPL-3.0-or-later
// What a program may see of the screen.
// From: slots/project/windows/Surface.qml and styles/windows/WindowCard.qml
pragma ComponentBehavior: Bound

import QtQuick
import qs.pieces as Pieces
import "../../../styles/windows"

WKeyPanel {
    id: root

    readonly property var share: root.services.share
    readonly property int columns: Math.max(1, Math.min(3, Math.floor((root.width - 72) / 216)))
    readonly property int rows: Math.ceil(root.share.entries.length / root.columns)

    slot: "share"
    side: "middle"

    card: Rectangle {
        id: card

        implicitWidth: root.columns * 216 + 24
        implicitHeight: list.y + Math.max(1, Math.min(3, root.rows)) * list.cellHeight + 112
        width: implicitWidth
        height: Math.min(implicitHeight, root.height - 48)
        color: Looks.colors.bgPanelBody
        Component.onCompleted: (root.share.searchable ? search : card).forceActiveFocus()
        Keys.onPressed: event => event.accepted = root.share.press(event.key, root.columns)

        WText {
            x: 16
            y: 16
            width: parent.width - 32
            elide: Text.ElideRight
            text: root.tr("Choose what to share")
            font.pixelSize: Looks.font.pixelSize.xlarger
            font.weight: Looks.font.weight.strong
        }

        WSearchField {
            id: search

            x: 16
            y: 52
            width: parent.width - 32
            visible: root.share.searchable
            placeholderText: root.tr("Search windows")
            onTextChanged: root.share.query = text
            Keys.onPressed: event => event.accepted = root.share.press(event.key, root.columns)
        }

        WText {
            anchors.centerIn: list
            visible: root.share.entries.length === 0
            text: root.tr("Nothing found")
            color: Looks.colors.subfg
        }

        GridView {
            id: list

            x: 12
            y: root.share.searchable ? 96 : 52
            width: parent.width - 24
            height: parent.height - y - 112
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            cellWidth: 216
            cellHeight: 164
            model: root.share.entries

            Connections {
                target: root.share

                function onIndexChanged(): void {
                    if (root.share.chosen)
                        list.positionViewAtIndex(root.share.index, GridView.Contain);
                }
            }

            delegate: Item {
                id: tile

                required property var modelData
                required property int index
                readonly property bool chosen: root.share.index === tile.index

                width: list.cellWidth
                height: list.cellHeight

                Rectangle {
                    anchors.fill: parent
                    anchors.margins: 4
                    radius: Looks.radius.large
                    color: area.containsMouse ? Looks.colors.bg2Hover : Looks.colors.bg1Base
                    border.width: tile.chosen ? 2 : 1
                    border.color: tile.chosen ? Looks.colors.accent : Looks.colors.bg2Border

                    Pieces.SharePicture {
                        id: picture

                        x: 8
                        y: 8
                        width: parent.width - 16
                        height: parent.height - 48
                        share: root.share
                        entry: tile.modelData
                    }

                    FluentIcon {
                        anchors.centerIn: picture
                        visible: !picture.hasContent && tile.modelData.kind !== "window"
                        icon: tile.modelData.kind === "region" ? "snip-rectangle" : "desktop"
                        implicitSize: 32
                        color: Looks.colors.fg
                    }

                    WAppIcon {
                        anchors.centerIn: picture
                        visible: !picture.hasContent && tile.modelData.kind === "window"
                        iconName: tile.modelData.app ?? ""
                        services: root.services
                        implicitSize: 36
                        tryCustomIcon: false
                    }

                    WAppIcon {
                        x: 10
                        anchors.verticalCenter: title.verticalCenter
                        visible: tile.modelData.kind === "window"
                        iconName: tile.modelData.app ?? ""
                        services: root.services
                        implicitSize: 16
                        tryCustomIcon: false
                    }

                    WText {
                        id: title

                        x: tile.modelData.kind === "window" ? 34 : 10
                        width: parent.width - x - 10
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 11
                        elide: Text.ElideRight
                        maximumLineCount: 1
                        text: tile.modelData.kind === "region" ? root.tr("Part of the screen") : tile.modelData.kind === "screen" ? root.tr("Screen %1").arg(tile.modelData.title) : tile.modelData.title
                    }

                    MouseArea {
                        id: area

                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: root.share.click(tile.index)
                        onDoubleClicked: root.share.submit()
                    }
                }
            }
        }

        Rectangle {
            x: 12
            anchors.bottom: foot.top
            anchors.bottomMargin: 4
            width: parent.width - 24
            height: 40
            radius: Looks.radius.medium
            color: "transparent"
            border.width: root.share.atRemember ? 2 : 0
            border.color: Looks.colors.accent

            WText {
                x: 8
                width: remember.x - 16
                anchors.verticalCenter: parent.verticalCenter
                elide: Text.ElideRight
                text: root.tr("Do not ask again, if the program remembers the choice")
            }

            WSwitch {
                id: remember

                anchors.right: parent.right
                anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                focusPolicy: Qt.NoFocus
                checked: root.share.remember
            }

            MouseArea {
                anchors.fill: parent
                onClicked: root.share.toggleRemember()
            }
        }

        Rectangle {
            id: foot

            anchors.bottom: parent.bottom
            width: parent.width
            height: 60
            color: Looks.colors.bgPanelFooter

            Row {
                anchors.right: parent.right
                anchors.rightMargin: 16
                anchors.verticalCenter: parent.verticalCenter
                spacing: 8

                WBorderedButton {
                    implicitWidth: 120
                    implicitHeight: 32
                    focusPolicy: Qt.NoFocus
                    enabled: root.share.listening && root.share.chosen !== null
                    checked: enabled
                    text: root.tr("Share")
                    horizontalAlignment: Text.AlignHCenter
                    onClicked: root.share.submit()
                }

                WBorderedButton {
                    implicitWidth: 120
                    implicitHeight: 32
                    focusPolicy: Qt.NoFocus
                    text: root.tr("Cancel")
                    horizontalAlignment: Text.AlignHCenter
                    onClicked: root.dismiss()
                }
            }
        }
    }
}
