// SPDX-License-Identifier: GPL-3.0-or-later
// From: DesktopWays.qml of windows and of nothing, and the first start
// How several screens share their desktops, one card with a small drawing for each way (hypr/hyprland/desktops.lua).
// kit: the colours, letters and words of a style; what it draws in another way it sets below
pragma ComponentBehavior: Bound

import QtQuick
import "Tint.js" as Tint

Flow {
    id: root

    required property var kit
    property string value: "separate"
    property color ground: "transparent"
    property color groundHovered: root.kit.cardHover
    property color groundPressed: root.groundHovered
    property var groundChosen: null
    property color chosenFg: root.kit.fg
    property color chosenSubfg: root.kit.subfg
    property bool outlined: true
    property real corner: root.kit.cardRadius
    property real room: 14
    readonly property color accent: root.kit.accent
    readonly property int columns: root.width < 560 ? 1 : 2

    // left, right: the desktops of two screens, the first of each is the one shown
    readonly property var ways: [
        { value: "separate", title: root.tr("Own desktops on each screen"), sub: root.tr("Each screen changes by itself"), left: ["1", "2"], right: ["1", "2", "3"], joined: false },
        { value: "linked", title: root.tr("All screens together"), sub: root.tr("One desktop covers all screens, as in Windows"), left: ["1", "2"], right: ["1", "2"], joined: true },
        { value: "shared", title: root.tr("One list for all"), sub: root.tr("Any screen shows any desktop; they change places"), left: ["1", "3"], right: ["2", "4"], joined: false },
        { value: "main", title: root.tr("Only the main screen changes"), sub: root.tr("The others always keep their windows"), left: ["1", "2", "3"], right: [""], joined: false }
    ]

    signal picked(value: string)

    function tr(text: string): string {
        return root.kit.tr(text);
    }

    component Screen: Rectangle {
        id: screen

        property var desktops: []
        required property color strong
        required property color soft

        width: 62
        height: 40
        radius: 4
        color: "transparent"
        border.width: 1.5
        border.color: screen.soft

        Row {
            anchors.centerIn: parent
            spacing: 3

            Repeater {
                model: screen.desktops

                Rectangle {
                    id: desk

                    required property int index
                    required property string modelData

                    width: desk.modelData === "" ? 46 : 15
                    height: 22
                    radius: 2
                    color: desk.index > 0 ? "transparent" : desk.modelData === "" ? screen.soft : root.accent
                    border.width: desk.index > 0 ? 1 : 0
                    border.color: screen.soft

                    Text {
                        anchors.centerIn: parent
                        text: desk.modelData
                        color: desk.index > 0 ? screen.strong : Tint.textOn(root.accent)
                        font.pixelSize: 11
                        font.family: root.kit.fontFamily
                    }
                }
            }
        }
    }

    // All as high as the one with the most words
    property real tallest: 76

    function measure(): void {
        root.tallest = Math.max(76, ...root.ways.map((_, i) => cards.itemAt(i)?.needs ?? 0));
    }

    spacing: 8

    Repeater {
        id: cards

        model: root.ways

        Rectangle {
            id: card

            required property var modelData
            readonly property bool chosen: card.modelData.value === root.value
            readonly property color strong: card.chosen ? root.chosenFg : root.kit.fg
            readonly property color soft: card.chosen ? root.chosenSubfg : root.kit.subfg

            width: (root.width - (root.columns - 1) * root.spacing) / root.columns
            height: root.tallest
            readonly property real needs: words.implicitHeight + 24
            onNeedsChanged: Qt.callLater(root.measure)
            Component.onCompleted: Qt.callLater(root.measure)
            activeFocusOnTab: true
            Keys.onSpacePressed: root.picked(card.modelData.value)
            Keys.onReturnPressed: event => card.enter(event)
            Keys.onEnterPressed: event => card.enter(event)

            // On the one that is chosen already the page may take the key
            function enter(event: var): void {
                event.accepted = !card.chosen;
                if (!card.chosen && !event.isAutoRepeat)
                    root.picked(card.modelData.value);
            }

            Rectangle {
                anchors.fill: parent
                anchors.margins: 3
                visible: card.activeFocus
                radius: Math.max(0, card.radius - 3)
                color: "transparent"
                border.width: 2
                border.color: card.strong
            }

            radius: root.corner
            color: card.chosen && root.groundChosen ? root.groundChosen : area.pressed ? root.groundPressed : area.containsMouse ? root.groundHovered : root.ground
            border.width: !root.outlined ? 0 : card.chosen ? 2 : 1
            border.color: card.chosen ? root.accent : root.kit.cardBorderColor

            Item {
                id: picture

                x: root.room
                width: 136
                height: 40
                anchors.verticalCenter: parent.verticalCenter

                Rectangle {
                    visible: card.modelData.joined
                    anchors.centerIn: parent
                    width: 20
                    height: 3
                    color: root.accent
                }
                Screen {
                    desktops: card.modelData.left
                    strong: card.strong
                    soft: card.soft
                }
                Screen {
                    x: 74
                    desktops: card.modelData.right
                    strong: card.strong
                    soft: card.soft
                }
            }

            Column {
                id: words

                anchors {
                    left: picture.right
                    leftMargin: 14
                    right: parent.right
                    rightMargin: root.room
                    verticalCenter: parent.verticalCenter
                }
                spacing: 2

                Text {
                    width: parent.width
                    text: card.modelData.title
                    wrapMode: Text.Wrap
                    maximumLineCount: 2
                    elide: Text.ElideRight
                    color: card.strong
                    font.pixelSize: 14
                    font.family: root.kit.fontFamily
                }
                Text {
                    width: parent.width
                    text: card.modelData.sub
                    wrapMode: Text.Wrap
                    maximumLineCount: 4
                    elide: Text.ElideRight
                    color: card.soft
                    font.pixelSize: 12
                    font.family: root.kit.fontFamily
                }
            }

            MouseArea {
                id: area

                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.picked(card.modelData.value)
            }
        }
    }
}
