// SPDX-License-Identifier: GPL-3.0-or-later
// How several screens share their desktops, one card with a small drawing for each way
// (hypr/hyprland/desktops.lua). Same file in the settings of windows and of nothing.
pragma ComponentBehavior: Bound

import QtQuick

Flow {
    id: root

    property var kit: null
    property string value: "separate"
    readonly property color fg: root.kit?.fg ?? "#f2f2f2"
    readonly property color subfg: root.kit?.subfg ?? "#9a9a9a"
    readonly property color accent: root.kit?.accent ?? "#4cc2ff"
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
        return root.kit?.tr?.(text) ?? text;
    }

    component Screen: Rectangle {
        id: screen

        property var desktops: []

        width: 62
        height: 40
        radius: 4
        color: "transparent"
        border.width: 1.5
        border.color: root.subfg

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
                    color: desk.index > 0 ? "transparent" : desk.modelData === "" ? root.subfg : root.accent
                    border.width: desk.index > 0 ? 1 : 0
                    border.color: root.subfg

                    Text {
                        anchors.centerIn: parent
                        text: desk.modelData
                        color: desk.index > 0 ? root.fg : Qt.colorEqual(root.accent, "#d71921") ? "#ffffff" : root.accent.hslLightness > 0.5 ? "#000000" : "#ffffff"
                        font.pixelSize: 11
                        font.family: root.kit?.fontFamily ?? "Noto Sans"
                    }
                }
            }
        }
    }

    // All as high as the one with the most words
    readonly property real tallest: {
        let most = 76;
        for (let i = 0; i < cards.count; i++)
            most = Math.max(most, (cards.itemAt(i)?.needs ?? 0));
        return most;
    }

    spacing: 8

    Repeater {
        id: cards

        model: root.ways

        Rectangle {
            id: card

            required property var modelData
            readonly property bool chosen: card.modelData.value === root.value

            width: (root.width - (root.columns - 1) * root.spacing) / root.columns
            height: root.tallest
            readonly property real needs: words.implicitHeight + 24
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
                border.color: root.fg
            }

            radius: root.kit?.cardRadius ?? 6
            color: area.containsMouse ? (root.kit?.cardHover ?? "#22ffffff") : "transparent"
            border.width: card.chosen ? 2 : 1
            border.color: card.chosen ? root.accent : (root.kit?.cardBorderColor ?? "#40808080")

            Item {
                id: picture

                x: 14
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
                }
                Screen {
                    x: 74
                    desktops: card.modelData.right
                }
            }

            Column {
                id: words

                anchors {
                    left: picture.right
                    leftMargin: 14
                    right: parent.right
                    rightMargin: 12
                    verticalCenter: parent.verticalCenter
                }
                spacing: 2

                Text {
                    width: parent.width
                    text: card.modelData.title
                    wrapMode: Text.Wrap
                    maximumLineCount: 2
                    elide: Text.ElideRight
                    color: root.fg
                    font.pixelSize: 14
                    font.family: root.kit?.fontFamily ?? "Noto Sans"
                }
                Text {
                    width: parent.width
                    text: card.modelData.sub
                    wrapMode: Text.Wrap
                    maximumLineCount: 4
                    elide: Text.ElideRight
                    color: root.subfg
                    font.pixelSize: 12
                    font.family: root.kit?.fontFamily ?? "Noto Sans"
                }
            }

            Tap {
                id: area

                activeFocusOnTab: false // What is around it has the keyboard

                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.picked(card.modelData.value)
            }
        }
    }
}
