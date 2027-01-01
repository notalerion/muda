// SPDX-License-Identifier: GPL-3.0-or-later
// Clipboard history, the simple version: a list, Enter or a click pastes.
// Beside the button that opened it, and with a right click there only its menu. For the default style; that of nothing is ClipPanel
pragma ComponentBehavior: Bound

import QtQuick
import qs.pieces
import "../../../styles/nothing"

PanelSurface {
    id: root

    readonly property var past: root.services.clipboard
    property var place: null

    // Where a card of this size goes: under or beside the button, or in the middle
    function cardX(width: real): real {
        const x = !root.place ? (root.width - width) / 2 : root.place.side === "left" ? root.place.x : root.place.x - width / 2;
        return Math.round(Math.max(8, Math.min(root.width - width - 8, x)));
    }

    function cardY(height: real): real {
        const y = !root.place ? (root.height - height) / 2 : root.place.side === "left" ? root.place.y - height / 2 : root.place.y;
        return Math.round(Math.max(8, Math.min(root.height - height - 8, y)));
    }

    slot: "clipboard"
    style: "nothing"
    overBar: true
    fresh: true

    GlyphTheme {
        id: theme

        tokens: root.tokens
        services: root.services
    }

    view: PanelView {
        focus: false
        firstFocus: null
        motion: way
        onOpening: {
            root.place = root.past.takePlace();
            content.active = true;
        }

        AtOnce {
            id: way
        }

        Loader {
            id: content

            x: root.cardX(width)
            y: root.cardY(height)
            active: false
            focus: true
            sourceComponent: root.place?.menu ? menuCard : listCard
        }
    }

    Component {
        id: menuCard

        Rectangle {
            id: menu

            property bool asking: false

            width: 260
            height: rows.height + 16
            radius: root.tokens.plain ? 25 : 20
            color: theme.s1
            border.width: root.tokens.plain ? 0 : 1
            border.color: theme.s3
            focus: true
            Component.onCompleted: menu.forceActiveFocus()

            MouseArea {
                anchors.fill: parent
            }

            Column {
                id: rows

                x: 8
                y: 8
                width: parent.width - 16

                KeyText {
                    tokens: root.tokens
                    visible: menu.asking
                    width: parent.width
                    padding: 12
                    wrapMode: Text.WordWrap
                    text: root.tr("Clear everything that is not pinned?")
                    color: theme.fg
                    px: 12
                }

                Repeater {
                    model: menu.asking ? [
                        { text: "Clear all", act: () => { root.past.clear(); root.dismiss(); } },
                        { text: "Cancel", act: () => root.dismiss() }
                    ] : [
                        { text: "Clear all", act: () => menu.asking = true },
                        { text: root.past.paused ? "Resume history" : "Pause history", act: () => { root.past.paused = !root.past.paused; root.dismiss(); } }
                    ]

                    Rectangle {
                        id: choice

                        required property var modelData

                        width: rows.width
                        height: 40
                        radius: 14
                        color: choiceArea.containsMouse ? theme.s3 : "transparent"

                        KeyText {
                            tokens: root.tokens
                            x: 12
                            anchors.verticalCenter: parent.verticalCenter
                            text: root.tr(choice.modelData.text)
                            color: theme.fg
                            px: 12
                        }

                        MouseArea {
                            id: choiceArea

                            anchors.fill: parent
                            hoverEnabled: true
                            onClicked: choice.modelData.act()
                        }
                    }
                }
            }
        }
    }

    Component {
        id: listCard

        Rectangle {
            id: card

            width: 440
            height: Math.min(560, root.height - 80)
            radius: root.tokens.plain ? 25 : 28
            color: theme.s1
            border.width: root.tokens.plain ? 0 : 1
            border.color: theme.s3

            focus: true
            Keys.onPressed: event => choice.press(event)
            Component.onCompleted: {
                choice.start();
                card.forceActiveFocus();
            }

            ClipboardChoice {
                id: choice

                past: root.past
                open: root.open
                list: list
                onDone: root.dismiss()
            }

            // A click on an empty place is not a click beside it
            MouseArea {
                anchors.fill: parent
            }

            KeyText {
                tokens: root.tokens
                x: 24
                y: 24
                text: root.tr("Clipboard")
                color: theme.fg
                px: 13
            }

            KeyText {
                tokens: root.tokens
                anchors.right: parent.right
                anchors.rightMargin: 24
                y: 24
                visible: choice.clearable
                text: root.tr("Clear all")
                color: clearArea.containsMouse ? theme.fg : theme.grey

                MouseArea {
                    id: clearArea

                    anchors.fill: parent
                    anchors.margins: -8
                    hoverEnabled: true
                    onClicked: root.past.clear()
                }
            }

            KeyText {
                tokens: root.tokens
                anchors.centerIn: parent
                width: parent.width - 64
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                visible: !["", "reading"].includes(choice.lacking)
                text: choice.lacking === "programs" ? root.tr("The programs cliphist and wl-clipboard are missing") : choice.lacking === "off" ? root.tr("Clipboard history is off. Click to turn it on") : choice.lacking === "failed" ? root.past.error : root.tr("Nothing here")
                color: theme.grey

                MouseArea {
                    anchors.fill: parent
                    enabled: choice.lacking === "off"
                    onClicked: root.past.setEnabled(true)
                }
            }

            ListView {
                id: list

                anchors.fill: parent
                anchors.topMargin: 56
                anchors.leftMargin: 16
                anchors.rightMargin: 16
                anchors.bottomMargin: 20
                clip: true
                spacing: 6
                visible: choice.lacking === ""
                model: choice.model

                delegate: Rectangle {
                    id: row

                    required property var modelData
                    required property int index
                    readonly property bool image: row.modelData.kind === "image"

                    width: ListView.view.width
                    height: row.image ? 116 : Math.max(48, words.height + 24)
                    radius: 16
                    color: rowArea.containsMouse || choice.at === row.index ? theme.s3 : theme.s2

                    MouseArea {
                        id: rowArea

                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: mouse => choice.take(row.modelData, mouse.modifiers)
                    }

                    Text {
                        id: words

                        x: 16
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - 160
                        visible: !row.image
                        text: row.modelData.text
                        textFormat: Text.PlainText
                        wrapMode: Text.Wrap
                        maximumLineCount: 3
                        elide: Text.ElideRight
                        color: theme.fg
                        font.family: root.tokens.plain ? root.tokens.fontFamily : theme.fonts.mono
                        font.pixelSize: 13
                    }

                    Image {
                        x: 16
                        y: 10
                        width: parent.width - 120
                        height: 96
                        visible: row.image
                        source: row.modelData.picture ? "file://" + row.modelData.picture : ""
                        sourceSize: Qt.size(600, 192)
                        cache: false
                        fillMode: Image.PreserveAspectFit
                        horizontalAlignment: Image.AlignLeft
                        asynchronous: true
                    }

                    Row {
                        anchors.right: parent.right
                        anchors.rightMargin: 8
                        anchors.verticalCenter: parent.verticalCenter

                        Repeater {
                            model: [
                                ...(row.image ? [] : [{ icon: "format_clear", says: root.tr("Paste as text"), lit: false, act: () => choice.pasteWords(row.modelData) }]),
                                { icon: "bookmark", says: row.modelData.pinned ? root.tr("Unpin item") : root.tr("Pin item"), lit: row.modelData.pinned, act: () => choice.pin(row.modelData) },
                                { icon: "delete", says: root.tr("Delete"), lit: false, act: () => choice.remove(row.modelData) }
                            ]

                            Item {
                                id: button

                                required property var modelData

                                width: 40
                                height: 40
                                Accessible.role: Accessible.Button
                                Accessible.name: button.modelData.says
                                Accessible.onPressAction: button.modelData.act()

                                readonly property color ink: button.modelData.lit ? theme.accent : buttonArea.containsMouse ? theme.fg : theme.grey

                                DotIcon {
                                    anchors.centerIn: parent
                                    visible: !root.tokens.plain
                                    name: button.modelData.icon
                                    size: 18
                                    color: button.ink
                                }

                                Text {
                                    anchors.centerIn: parent
                                    visible: Boolean(root.tokens.plain)
                                    text: button.modelData.icon
                                    color: button.ink
                                    font.family: "Material Symbols Rounded"
                                    font.pixelSize: 20
                                }

                                MouseArea {
                                    id: buttonArea

                                    anchors.fill: parent
                                    hoverEnabled: true
                                    onClicked: button.modelData.act()
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
