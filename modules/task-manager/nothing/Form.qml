// SPDX-License-Identifier: GPL-3.0-or-later
// From: upstream/glyph-rice/config/quickshell/glyph/prefs/Prefs.qml, components/Stage.qml (GPL-3.0)
// The form of a window of ours in nothing: names at the left, the page beside them, what the keys do below.
// ui: colours and fonts of the face. win: the window. entries: [{ id, word, mark }].
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell

Item {
    id: root

    property var ui: null
    property var win: null
    property var tr: text => text
    property var entries: []
    property string current: ""
    property string headline: ""
    property bool whole: true
    property bool deep: false
    property bool searches: true
    readonly property bool flat: stage.width < 1200
    readonly property real pageWidth: page.width
    readonly property alias names: names
    default property alias body: body.data
    property alias tools: tools.data
    property alias over: over.data
    signal picked(id: string)
    signal entered
    signal searchAsked
    signal backAsked

    function typed(event: var): bool {
        return root.searches && !(event.modifiers & (Qt.ControlModifier | Qt.MetaModifier | Qt.AltModifier)) && /[^\s\x00-\x1f\x7f-\x9f]/.test(event.text);
    }

    Rectangle {
        anchors.fill: parent
        color: root.ui.base
    }

    MouseArea {
        anchors.fill: parent
        onPressed: {
            names.forceActiveFocus();
            if (!root.whole)
                root.win.startSystemMove();
        }
    }

    Item {
        id: stage

        readonly property real smallestReadable: 0.9
        readonly property real s: Math.max(smallestReadable, Math.min(root.width / 1920, root.height / 1080))
        readonly property real start: root.flat ? 24 : Math.max(48, Math.min(150, width * 150 / 1920))
        readonly property real middle: root.flat ? 24 : Math.min(800, width * 800 / 1920)

        width: root.width / s
        height: root.height / s
        scale: s
        transformOrigin: Item.TopLeft

        Names {
            id: names

            readonly property real room: stage.height - 190

            x: stage.start
            y: root.flat ? 20 : 60 + Math.max(0, (room - contentHeight) / 2)
            width: root.flat ? stage.width - 48 : stage.middle - stage.start - 48
            height: root.flat ? 44 : Math.min(contentHeight, room)
            ui: root.ui
            flat: root.flat
            entries: root.entries
            current: root.current
            onPicked: id => root.picked(id)
            onEntered: root.entered()
        }

        Item {
            id: page

            x: stage.middle
            y: root.flat ? 84 : 60
            width: root.flat ? stage.width - 48 : Math.min(1000, stage.width - stage.middle - 60)
            height: stage.height - y - (root.flat ? 60 : 130)

            Label {
                visible: !root.flat
                height: 32
                verticalAlignment: Text.AlignVCenter
                width: Math.max(0, parent.width - tools.childrenRect.width - 24)
                elide: Text.ElideRight
                text: root.headline
            }

            Flow {
                id: tools

                anchors.right: parent.right
                width: root.flat ? parent.width : parent.width * 0.75
                layoutDirection: root.flat ? Qt.LeftToRight : Qt.RightToLeft
                spacing: 8
            }

            Item {
                id: body

                y: Math.max(root.flat ? 0 : 32, tools.height) + 16
                width: parent.width
                height: parent.height - y
            }
        }

        Row {
            x: stage.start
            anchors.bottom: parent.bottom
            anchors.bottomMargin: root.flat ? 22 : 70
            spacing: root.flat ? 24 : 34

            Hint {
                visible: !root.flat
                text: "↑↓ " + root.tr("section")
            }
            Hint {
                visible: !root.flat
                text: root.tr("tab") + " · " + root.tr("into the page")
            }
            Hint {
                visible: root.searches && !root.flat
                text: root.tr("type to search")
                press: () => root.searchAsked()
            }
            Hint {
                text: root.whole ? root.tr("own window") : root.tr("whole screen")
                press: () => root.whole = !root.whole
            }
            Hint {
                visible: !root.whole
                text: root.tr("minimize")
                press: () => Quickshell.execDetached(["hyprctl", "eval", "require('hyprland.minimize').minimize()"])
            }
            Hint {
                text: "esc " + (root.deep ? root.tr("back") : root.tr("close"))
                press: () => root.backAsked()
            }
        }

        Item {
            id: over

            anchors.fill: parent
        }
    }

    component Label: Text {
        textFormat: Text.PlainText
        color: root.ui.dim
        font.family: root.ui.monoFont
        font.pixelSize: 12
        font.letterSpacing: 1.6
        font.capitalization: Font.AllUppercase
    }

    component Hint: Label {
        id: hint

        property var press: null

        color: hint.press && over.hovered ? root.ui.text : root.ui.dim
        Accessible.role: hint.press ? Accessible.Button : Accessible.StaticText
        Accessible.name: text
        Accessible.onPressAction: hint.press?.()

        HoverHandler {
            id: over

            enabled: hint.press !== null
            cursorShape: Qt.PointingHandCursor
        }

        TapHandler {
            enabled: hint.press !== null
            onTapped: hint.press()
        }
    }
}
