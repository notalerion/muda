// SPDX-License-Identifier: GPL-3.0-or-later
// From: upstream/glyph-rice/config/quickshell/glyph/quick/Quick.qml
pragma ComponentBehavior: Bound

import QtQuick
import qs.pieces
import "../../../styles/nothing/glyph"

Rectangle {
    id: sl

    property real value
    property real to: 1
    readonly property real mark: 1 / sl.to
    property string icon
    property bool sign: false
    property bool box: false
    readonly property real shown: Math.max(0, area.pressed ? area.v : sl.value)

    signal moved(real v)
    signal signTapped
    signal menu

    width: parent?.width ?? 0
    height: 54
    radius: Theme.corner(27)
    color: Theme.tile("quick")
    activeFocusOnTab: true

    Keys.onPressed: event => {
        const by = [Qt.Key_Left, Qt.Key_Down].includes(event.key) ? -0.05 : [Qt.Key_Right, Qt.Key_Up].includes(event.key) ? 0.05 : 0;
        if (by !== 0)
            sl.moved(Math.max(0, Math.min(sl.to, sl.shown + by)));
        else if (sl.sign && [Qt.Key_Return, Qt.Key_Enter, Qt.Key_Space].includes(event.key) && !(event.modifiers & Qt.ShiftModifier))
            sl.signTapped();
        else if (sl.box && [Qt.Key_Menu, Qt.Key_Return].includes(event.key))
            sl.menu();
        else
            return;
        event.accepted = true;
    }

    Rectangle {
        anchors { fill: parent; margins: -4 }
        visible: sl.activeFocus
        radius: sl.radius + 4
        color: "transparent"
        border { width: 2; color: Theme.fg }
    }

    Row {
        x: 10
        anchors.verticalCenter: parent.verticalCenter
        spacing: 11 - 2.8

        Repeater {
            model: Math.max(0, Math.floor((sl.width - 20) / 11) + 1)

            Rectangle {
                width: 2.8
                height: 2.8
                radius: 1.4
                color: Theme.mute
            }
        }
    }

    Rectangle {
        width: Math.max(height, sl.width * Math.min(1, sl.shown / sl.to))
        height: parent.height
        radius: Theme.corner(27)
        color: Theme.fg

        Icon {
            x: 18
            anchors.verticalCenter: parent.verticalCenter
            text: sl.icon
            font.pixelSize: 21
            color: Theme.ink
        }
    }

    Rectangle {
        visible: sl.mark < 1
        anchors.verticalCenter: parent.verticalCenter
        x: sl.width * sl.mark - width / 2
        width: 6
        height: 6
        radius: 3
        color: Theme.red
    }

    MouseArea {
        id: area

        property real v
        property real wacc: 0

        anchors.fill: parent
        preventStealing: true
        cursorShape: Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton

        function set(x: real): void {
            area.v = Loud.held(Math.max(0, Math.min(1, x / area.width)), sl.mark) * sl.to;
            sl.moved(area.v);
        }
        onPressed: e => {
            if (e.button === Qt.RightButton) {
                if (sl.box)
                    sl.menu();
                e.accepted = false;
            } else {
                area.set(e.x);
            }
        }
        onPositionChanged: e => area.set(e.x)
        onWheel: e => {
            area.wacc += (e.inverted ? -1 : 1) * (e.angleDelta.y || -e.angleDelta.x) / 120 * 0.05 * (e.phase === Qt.NoScrollPhase ? 1 : 0.25);
            if (Math.abs(area.wacc) < 0.02)
                return;
            sl.moved(Math.max(0, Math.min(sl.to, sl.shown + area.wacc)));
            area.wacc = 0;
        }
    }

    Tap {
        visible: sl.sign
        anchors { fill: undefined; left: parent.left; top: parent.top; bottom: parent.bottom }
        width: 54
        activeFocusOnTab: false
        onTapped: sl.signTapped()
        onMenu: sl.menu()
    }

    Rectangle {
        anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
        width: number.width + 16
        height: number.height + 8
        radius: Theme.corner(10)
        color: Theme.s2

        Lb {
            id: number

            anchors.centerIn: parent
            text: Math.round(sl.shown * 100)
        }

        Tap {
            enabled: sl.box
            visible: sl.box
            radius: 10
            activeFocusOnTab: false
            onTapped: sl.menu()
            onMenu: sl.menu()
        }
    }
}
