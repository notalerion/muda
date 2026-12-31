// SPDX-License-Identifier: GPL-3.0-or-later
// From: upstream/glyph-rice/config/quickshell/glyph/prefs/Pick.qml, its pills (GPL-3.0); the small drawings are ours
pragma ComponentBehavior: Bound

import QtQuick
import qs.pieces
import "pages"

Flow {
    id: root

    property var control: null
    property var kit: null
    property var tokens: ({})
    readonly property string value: String(root.control?.value ?? "separate")
    readonly property color fg: root.kit.fg
    readonly property color subfg: root.kit.subfg
    readonly property color accent: root.kit.accent
    readonly property int columns: root.width < 560 ? 1 : 2

    // left, right: the desktops of two screens, the first of each is the one shown
    readonly property var ways: [
        { value: "separate", title: root.tr("Own desktops on each screen"), sub: root.tr("Each screen changes by itself"), left: ["1", "2"], right: ["1", "2", "3"], joined: false },
        { value: "linked", title: root.tr("All screens together"), sub: root.tr("One desktop covers all screens, as in Windows"), left: ["1", "2"], right: ["1", "2"], joined: true },
        { value: "shared", title: root.tr("One list for all"), sub: root.tr("Any screen shows any desktop; they change places"), left: ["1", "3"], right: ["2", "4"], joined: false },
        { value: "main", title: root.tr("Only the main screen changes"), sub: root.tr("The others always keep their windows"), left: ["1", "2", "3"], right: [""], joined: false }
    ]

    function tr(text: string): string {
        return root.kit.tr(text);
    }

    component Screen: Rectangle {
        id: screen

        property var desktops: []
        property color strong: root.fg
        property color soft: root.subfg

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
            readonly property color strong: card.chosen ? root.kit.ink : root.fg
            readonly property color soft: card.chosen ? root.kit.quiet : root.subfg

            width: (root.width - (root.columns - 1) * root.spacing) / root.columns
            height: root.tallest
            readonly property real needs: words.implicitHeight + 24
            onNeedsChanged: Qt.callLater(root.measure)
            Component.onCompleted: Qt.callLater(root.measure)
            activeFocusOnTab: true
            Keys.onSpacePressed: root.control.picked(card.modelData.value)
            Keys.onReturnPressed: event => card.enter(event)
            Keys.onEnterPressed: event => card.enter(event)

            // On the one that is chosen already the page may take the key
            function enter(event: var): void {
                event.accepted = !card.chosen;
                if (!card.chosen && !event.isAutoRepeat)
                    root.control.picked(card.modelData.value);
            }

            Rectangle {
                anchors.fill: parent
                anchors.margins: 4
                visible: card.activeFocus
                radius: card.radius - 4
                color: "transparent"
                border.width: 2
                border.color: card.strong
            }

            radius: 32
            color: card.chosen ? root.kit.fg : area.pressed ? root.kit.quiet : area.containsMouse ? root.kit.trackBg : root.kit.tile

            Item {
                id: picture

                x: 24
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
                    rightMargin: 24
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

            Tap {
                id: area

                activeFocusOnTab: false // What is around it has the keyboard

                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: root.control.picked(card.modelData.value)
            }
        }
    }
}
