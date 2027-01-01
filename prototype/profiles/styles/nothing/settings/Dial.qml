// SPDX-License-Identifier: GPL-3.0-or-later
// From: upstream/glyph-rice/config/quickshell/glyph/prefs/Dial.qml (GPL-3.0)
pragma ComponentBehavior: Bound

import QtQuick
import ".."

Column {
    id: root

    property var kit: null
    property real value: 0
    property real from: 0
    property real to: 100
    property real step: 1
    property real stride: 5
    property int n: 40
    property real size: 150
    property string label: ""
    property string text: String(Math.round(root.v))
    property real v: root.value

    readonly property color fg: root.kit.fg
    readonly property real dot: Math.max(5, root.size / 26)
    readonly property int lit: Math.round(root.n * (root.v - root.from) / Math.max(root.step, root.to - root.from))

    signal moved(v: real)

    function put(x: real): void {
        const next = Math.max(root.from, Math.min(root.to, root.from + Math.round((x - root.from) / root.step) * root.step));
        if (next === root.v)
            return;
        root.v = next;
        root.moved(next);
        settle.restart();
    }

    onValueChanged: {
        if (!area.pressed && !settle.running)
            root.v = root.value;
    }

    spacing: 6
    activeFocusOnTab: root.enabled
    opacity: root.enabled ? 1 : 0.42
    Accessible.role: Accessible.Slider
    Accessible.name: root.label
    Keys.onLeftPressed: root.put(root.v - root.stride)
    Keys.onRightPressed: root.put(root.v + root.stride)

    Timer {
        id: settle

        interval: 400
        onTriggered: {
            if (!area.pressed)
                root.v = root.value;
        }
    }

    Item {
        width: root.size
        height: root.size

        Repeater {
            model: root.n

            Rectangle {
                required property int index
                readonly property real angle: index / root.n * 2 * Math.PI - Math.PI / 2
                readonly property real across: index === root.lit - 1 ? root.dot * 1.7 : root.dot

                x: root.size / 2 + (root.size / 2 - root.dot) * Math.cos(angle) - across / 2
                y: root.size / 2 + (root.size / 2 - root.dot) * Math.sin(angle) - across / 2
                width: across
                height: across
                radius: across / 2
                color: index < root.lit ? root.fg : root.kit.trackBg
            }
        }
        GlyphNum {
            anchors.centerIn: parent
            text: root.text
            px: Math.round(Math.max(26, Math.min(root.size * 0.3, root.size * 1.1 / Math.max(1, root.text.length))))
            color: root.fg
        }
        MouseArea {
            id: area

            property real last: -1
            property real turned: 0

            function at(x: real, y: real): void {
                if (Math.hypot(x - width / 2, y - height / 2) < width * 0.2)
                    return;
                const part = (Math.atan2(x - width / 2, height / 2 - y) / (2 * Math.PI) + 1) % 1;
                if (area.last >= 0 && Math.abs(part - area.last) > 0.5) {
                    root.put(area.last > 0.5 ? root.to : root.from);
                    return;
                }
                area.last = part;
                root.put(root.from + part * (root.to - root.from));
            }

            anchors.fill: parent
            preventStealing: true
            cursorShape: Qt.PointingHandCursor
            onPressed: mouse => {
                area.last = -1;
                root.forceActiveFocus();
                area.at(mouse.x, mouse.y);
            }
            onPositionChanged: mouse => area.at(mouse.x, mouse.y)
            onReleased: settle.restart()
            onWheel: wheel => {
                wheel.accepted = root.activeFocus;
                if (!root.activeFocus)
                    return;
                area.turned += wheel.angleDelta.y;
                const steps = Math.trunc(area.turned / 120);
                area.turned -= steps * 120;
                root.put(root.v + steps * root.stride);
            }
        }
    }
    Rectangle {
        anchors.horizontalCenter: parent.horizontalCenter
        width: Math.min(root.size + 24, name.implicitWidth + 24)
        height: name.implicitHeight + 12
        radius: height / 2
        color: root.activeFocus ? root.fg : "transparent"

        GlyphLabel {
            id: name

            anchors.centerIn: parent
            width: Math.min(implicitWidth, root.size)
            text: root.label
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            maximumLineCount: 2
            elide: Text.ElideRight
            color: root.activeFocus ? root.kit.ink : root.kit.subfg
        }
    }
}
