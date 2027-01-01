// SPDX-License-Identifier: GPL-3.0-or-later
// New: from shell/modules/look, as the questions of Extras.qml are; the rows of Settings live only in its pages
pragma ComponentBehavior: Bound

import QtQuick
import Caelestia.I18n
import qs.modules.look

// One game: its limit of frames, and whether the strip with numbers may come into it
FocusScope {
    id: root

    required property var games
    property var game: null
    readonly property var numbers: root.games.numbers
    readonly property var limit: root.numbers.limits[root.game?.id ?? ""] ?? 0
    readonly property bool out: root.numbers.isLeftOut(root.game?.id ?? "")
    readonly property bool usual: [0, 30, 60, "screen"].includes(root.limit)

    signal closed

    function fill(): void {
        own.text = root.usual ? "" : String(root.limit);
    }

    function takeOwn(): void {
        const wanted = Number(own.text);
        if (root.game && wanted >= 10)
            root.numbers.setLimit(root.game.id, wanted);
    }

    function close(): void {
        root.takeOwn();
        root.closed();
    }

    visible: root.game !== null
    onGameChanged: {
        Qt.callLater(root.fill);
        if (root.game)
            root.forceActiveFocus();
    }
    Keys.onEscapePressed: root.closed()

    Rectangle {
        anchors.fill: parent
        color: Qt.alpha(Look.bg, 0.7)
    }
    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        onClicked: root.close()
        onWheel: event => event.accepted = true
    }
    Rectangle {
        anchors.centerIn: parent
        width: Math.min(560, root.width - 48)
        height: content.height + 48
        radius: Look.radius
        color: Look.bg
        border.width: 1
        border.color: Look.fieldLine

        MouseArea {
            anchors.fill: parent
        }
        Column {
            id: content

            x: 24
            y: 24
            width: parent.width - 48
            spacing: 12

            LookText {
                width: parent.width
                text: root.game?.title ?? ""
                font.family: Look.titleFont
                font.pixelSize: 22
                maximumLineCount: 1
                elide: Text.ElideRight
            }
            LookText {
                text: Tr.tr("Most frames each second")
            }
            Flow {
                width: parent.width
                spacing: 8
                enabled: root.numbers.there
                opacity: enabled ? 1 : 0.4

                Repeater {
                    model: [
                        { value: 0, name: Tr.tr("No limit") },
                        { value: 30, name: "30" },
                        { value: 60, name: "60" },
                        { value: "screen", name: Tr.tr("As the screen (%1)").arg(root.numbers.screenRate) }
                    ]

                    LookButton {
                        required property var modelData

                        text: modelData.name
                        primary: modelData.value === root.limit
                        onClicked: {
                            own.text = "";
                            root.numbers.setLimit(root.game.id, modelData.value);
                        }
                    }
                }
                LookField {
                    id: own

                    implicitWidth: 160
                    keepsEnter: true
                    hint: Tr.tr("Own number")
                    input.validator: IntValidator {
                        bottom: 10
                        top: 1000
                    }
                    input.onEditingFinished: root.takeOwn()
                }
            }
            LookRow {
                width: parent.width
                enabled: root.numbers.there
                opacity: enabled ? 1 : 0.4
                toggle: true
                title: Tr.tr("Leave this game alone")
                sub: Tr.tr("No numbers and no limit, for a game whose protection against cheating refuses them")
                chosen: root.out
                onClicked: root.numbers.leaveOut(root.game, !root.out)
            }
            LookText {
                width: parent.width
                visible: text !== ""
                soft: true
                font.pixelSize: Look.subText
                wrapMode: Text.WordWrap
                text: root.numbers.note
            }
            LookButton {
                anchors.right: parent.right
                text: Tr.tr("Close")
                onClicked: root.close()
            }
        }
    }
}
