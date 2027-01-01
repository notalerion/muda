// SPDX-License-Identifier: GPL-3.0-or-later
// What a program may see of the screen. The default style uses it too.
// From: slots/project/nothing/Surface.qml
pragma ComponentBehavior: Bound

import QtQuick
import qs.pieces
import "../../../styles/nothing"

KeyPanel {
    id: root

    readonly property var share: root.services.share
    readonly property bool plain: Boolean(root.tokens?.plain)
    readonly property color lit: root.plain ? root.theme.accent : root.theme.fg
    readonly property int columns: Math.max(1, Math.min(3, Math.floor((root.width - 88) / 220)))
    readonly property int rows: Math.ceil(root.share.entries.length / root.columns)
    readonly property int room: root.height - (root.share.searchable ? 300 : 244)

    slot: "share"

    component Choice: Rectangle {
        id: button

        property string label: ""
        property bool on: false

        signal pressed

        width: Math.max(132, words.implicitWidth + 32)
        height: 44
        radius: 18
        opacity: button.enabled ? 1 : 0.4
        color: button.on ? root.lit : area.containsMouse ? root.theme.s3 : root.theme.s2

        KeyText {
            id: words

            anchors.centerIn: parent
            tokens: root.tokens
            text: button.label
            color: button.on ? root.theme.bg : root.theme.fg
            px: 11
        }

        MouseArea {
            id: area

            anchors.fill: parent
            hoverEnabled: true
            onClicked: button.pressed()
        }
    }

    component AppPicture: Item {
        id: sign

        required property string app
        property int size: 20

        width: sign.size
        height: sign.size

        GlyphAppIcon {
            visible: !root.plain
            active: !root.plain
            services: root.services
            iconName: sign.app
            badgeSize: sign.size
            plateColor: root.theme.s3
            borderColor: root.theme.s3
        }

        Image {
            anchors.fill: parent
            visible: root.plain
            source: root.plain ? root.services.apps.iconFor(sign.app) : ""
            sourceSize: Qt.size(sign.size * 2, sign.size * 2)
        }
    }

    card: Column {
        id: card

        padding: 22
        spacing: 16
        Component.onCompleted: (root.share.searchable ? search.input : card).forceActiveFocus()
        Keys.onPressed: event => event.accepted = root.share.press(event.key, root.columns)

        KeyText {
            anchors.horizontalCenter: parent.horizontalCenter
            tokens: root.tokens
            text: root.tr("Choose what to share")
            color: root.theme.fg
            px: 14
        }

        KeySearch {
            id: search

            visible: root.share.searchable
            width: list.width
            tokens: root.tokens
            theme: root.theme
            hint: root.tr("Search windows")
            onTextChanged: root.share.query = text
            input.Keys.onPressed: event => event.accepted = root.share.press(event.key, root.columns)
        }

        GridView {
            id: list

            width: root.columns * cellWidth
            height: Math.min(Math.max(1, Math.min(3, root.rows)) * cellHeight, root.room)
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            cellWidth: 220
            cellHeight: 168
            model: root.share.entries

            KeyText {
                anchors.centerIn: parent
                visible: root.share.entries.length === 0
                tokens: root.tokens
                text: root.tr("Nothing found")
                color: root.theme.grey
            }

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
                readonly property color ink: tile.chosen ? root.theme.bg : root.theme.fg

                width: list.cellWidth
                height: list.cellHeight

                Rectangle {
                    anchors.fill: parent
                    anchors.margins: 5
                    radius: 18
                    color: tile.chosen ? root.lit : area.containsMouse ? root.theme.s3 : root.theme.s2

                    SharePicture {
                        id: picture

                        x: 10
                        y: 10
                        width: parent.width - 20
                        height: parent.height - 50
                        share: root.share
                        entry: tile.modelData
                    }

                    KeyIcon {
                        anchors.centerIn: picture
                        visible: !picture.hasContent && tile.modelData.kind !== "window"
                        tokens: root.tokens
                        theme: root.theme
                        button: false
                        size: 32
                        lit: tile.chosen
                        name: tile.modelData.kind === "region" ? "expand_content" : "monitor"
                        symbol: tile.modelData.kind === "region" ? "screenshot_region" : "desktop_windows"
                    }

                    AppPicture {
                        anchors.centerIn: picture
                        visible: !picture.hasContent && tile.modelData.kind === "window"
                        app: tile.modelData.app ?? ""
                        size: 40
                    }

                    AppPicture {
                        x: 12
                        anchors.verticalCenter: title.verticalCenter
                        visible: tile.modelData.kind === "window"
                        app: tile.modelData.app ?? ""
                    }

                    KeyText {
                        id: title

                        x: tile.modelData.kind === "window" ? 40 : 14
                        width: parent.width - x - 12
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 13
                        elide: Text.ElideRight
                        maximumLineCount: 1
                        tokens: root.tokens
                        text: tile.modelData.kind === "region" ? root.tr("Part of the screen") : tile.modelData.kind === "screen" ? root.tr("Screen %1").arg(tile.modelData.title) : tile.modelData.title
                        color: tile.ink
                        px: 11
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
            width: list.width
            height: 40
            radius: 18
            color: over.containsMouse ? root.theme.s3 : "transparent"
            border.width: root.share.atRemember ? 2 : 0
            border.color: root.lit

            Rectangle {
                id: mark

                x: 14
                anchors.verticalCenter: parent.verticalCenter
                width: 16
                height: 16
                radius: 8
                color: root.share.remember ? root.lit : "transparent"
                border.width: 2
                border.color: root.share.remember ? root.lit : root.theme.grey
            }

            KeyText {
                x: 42
                width: parent.width - 56
                anchors.verticalCenter: parent.verticalCenter
                elide: Text.ElideRight
                tokens: root.tokens
                text: root.tr("Do not ask again, if the program remembers the choice")
                color: root.theme.fg
                px: 10
            }

            MouseArea {
                id: over

                anchors.fill: parent
                hoverEnabled: true
                onClicked: root.share.toggleRemember()
            }
        }

        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 8

            Choice {
                label: root.tr("Cancel")
                onPressed: root.dismiss()
            }

            Choice {
                label: root.tr("Share")
                enabled: root.share.listening && root.share.chosen !== null
                on: enabled
                onPressed: root.share.submit()
            }
        }
    }
}
