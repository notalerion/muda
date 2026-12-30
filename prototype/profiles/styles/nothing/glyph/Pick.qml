// SPDX-License-Identifier: GPL-3.0-or-later
// From: upstream/glyph-rice/config/quickshell/glyph/prefs/Pick.qml
pragma ComponentBehavior: Bound

import QtQuick

Rectangle {
    id: root

    property string label: ""
    property var opts: []
    property int cur: -1
    readonly property real seg: Math.max(104, longest.implicitWidth + 30)
    signal picked(int index)

    width: head.width + root.opts.length * root.seg + 8
    height: 64
    radius: Theme.corner(32)
    color: Theme.s2
    border { width: root.activeFocus ? 1 : 0; color: Theme.fg }
    activeFocusOnTab: true
    Accessible.role: Accessible.ComboBox
    Accessible.name: `${root.label} ${root.opts[root.cur] ?? ""}`
    Keys.onPressed: event => {
        const n = root.opts.length;
        if (event.key === Qt.Key_Left)
            root.picked((Math.max(root.cur, 0) + n - 1) % n);
        else if (event.key === Qt.Key_Right || event.key === Qt.Key_Space)
            root.picked((root.cur + 1) % n);
        else
            return;
        event.accepted = true;
    }

    Lb {
        id: longest

        visible: false
        text: root.opts.reduce((a, b) => b.length > a.length ? b : a, "")
    }
    Lb {
        id: head

        anchors.verticalCenter: parent.verticalCenter
        leftPadding: 28
        rightPadding: 14
        text: root.label
        color: root.activeFocus ? Theme.fg : Theme.grey
    }
    Rectangle {
        visible: root.cur >= 0
        x: head.width + 4 + root.cur * root.seg
        y: 6
        width: root.seg
        height: root.height - 12
        radius: height / 2
        color: Theme.fg

        Behavior on x {
            NumberAnimation {
                duration: Theme.t
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Theme.glide
            }
        }
    }
    Repeater {
        model: root.opts

        Lb {
            id: part

            required property string modelData
            required property int index

            x: head.width + 4 + part.index * root.seg
            width: root.seg
            height: root.height
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            elide: Text.ElideRight
            text: part.modelData
            color: part.index === root.cur ? Theme.ink : area.containsMouse ? Theme.fg : Theme.grey

            MouseArea {
                id: area

                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.picked(part.index)
            }
        }
    }
}
