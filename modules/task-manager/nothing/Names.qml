// SPDX-License-Identifier: GPL-3.0-or-later
// From: upstream/glyph-rice/config/quickshell/glyph/prefs/Prefs.qml (GPL-3.0), the column of sections
pragma ComponentBehavior: Bound

import QtQuick

ListView {
    id: root

    property var ui: null
    property var entries: []
    property string current: ""
    property bool flat: false
    readonly property var glide: [0.25, 1, 0.5, 1, 1, 1]
    readonly property real big: flat ? 40 / 112 : 1
    readonly property real small: flat ? 26 / 112 : 46 / 112
    readonly property int point: flat ? 12 : 26
    signal picked(id: string)
    signal entered

    function step(by: int): void {
        const n = root.entries.length;
        if (n)
            root.picked(root.entries[(Math.max(0, root.currentIndex) + by + n) % n].id);
    }

    orientation: flat ? ListView.Horizontal : ListView.Vertical
    spacing: flat ? 24 : 15
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    keyNavigationEnabled: false
    activeFocusOnTab: true
    cacheBuffer: 10000
    model: entries.length
    currentIndex: entries.findIndex(e => e.id === current)
    highlightRangeMode: ListView.ApplyRange
    preferredHighlightBegin: (flat ? width : height) / 2 - 60
    preferredHighlightEnd: (flat ? width : height) / 2 + 60
    highlightMoveDuration: 350
    highlight: Item {}
    Accessible.role: Accessible.PageTabList
    Keys.onPressed: event => {
        const by = ({ [Qt.Key_Up]: -1, [Qt.Key_Down]: 1 })[event.key];
        if (by)
            root.step(by);
        else if ([Qt.Key_Right, Qt.Key_Return, Qt.Key_Enter].includes(event.key) || event.key === Qt.Key_Tab && !event.modifiers)
            root.entered();
        else
            return;
        event.accepted = true;
    }

    delegate: Item {
        id: word

        required property int index
        readonly property var entry: root.entries[index] ?? ({ id: "", word: "", mark: "" })
        readonly property bool on: ListView.isCurrentItem
        readonly property real start: on ? root.point * 2 : 0
        readonly property real room: root.flat ? 10000 : root.width - start - (mark.visible ? mark.width + 14 : 0)
        readonly property real grown: Math.min(on ? root.big : root.small, room / Math.max(1, name.implicitWidth))

        width: root.flat ? start + name.implicitWidth * grown + (mark.visible ? mark.width + 10 : 0) : root.width
        height: root.flat ? root.height : on ? Math.max(42, 98 * grown) : 42
        Accessible.role: Accessible.PageTab
        Accessible.name: entry.mark ? `${entry.word}, ${entry.mark}` : entry.word
        Accessible.selected: on
        Accessible.onPressAction: root.picked(entry.id)

        Behavior on height {
            NumberAnimation {
                duration: 350
                easing.type: Easing.BezierSpline
                easing.bezierCurve: root.glide
            }
        }

        Rectangle {
            visible: word.on
            anchors.verticalCenter: parent.verticalCenter
            width: root.point
            height: width
            radius: width / 2
            color: root.ui.point
        }

        Digits {
            id: name

            x: word.start
            anchors.verticalCenter: parent.verticalCenter
            ui: root.ui
            size: 112
            font.capitalization: Font.AllUppercase
            transformOrigin: Item.Left
            scale: word.grown
            color: word.on || over.hovered ? root.ui.text : root.ui.quiet
            text: word.entry.word

            Behavior on scale {
                NumberAnimation {
                    duration: 350
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: root.glide
                }
            }
        }

        Words {
            id: mark

            visible: text !== ""
            x: word.start + name.implicitWidth * word.grown + 10
            y: word.on ? 10 : 4
            ui: root.ui
            mono: true
            size: 13
            color: word.on ? root.ui.text : root.ui.dim
            text: word.entry.mark ?? ""
        }

        HoverHandler {
            id: over

            cursorShape: Qt.PointingHandCursor
        }

        TapHandler {
            onTapped: {
                root.forceActiveFocus();
                root.picked(word.entry.id);
            }
        }
    }
}
