// SPDX-License-Identifier: GPL-3.0-or-later
// From: upstream/glyph-rice/config/quickshell/glyph/prefs/Prefs.qml, the line of minutes of IDLE (GPL-3.0)
pragma ComponentBehavior: Bound

import QtQuick
import ".."
import "pages"

Item {
    id: root

    property var control: null
    property var kit: null
    property var tokens: ({})

    readonly property color fg: root.kit?.fg ?? "#f2f2f2"
    readonly property color grey: root.kit?.subfg ?? "#8c8c8c"
    readonly property color off: root.kit?.trackBg ?? "#262626"
    readonly property real value: Math.max(0, Math.min(1, Number(root.control?.value ?? 0)))
    readonly property bool usable: root.control?.enabled ?? true
    readonly property string iconKey: {
        const raw = String(root.control?.icon ?? "");
        return raw === "" ? "" : String(root.kit?.icon(raw) ?? raw);
    }

    function move(next: real): void {
        if (typeof root.control?.moved === "function")
            root.control.moved(Math.max(0, Math.min(1, next)));
    }

    implicitWidth: 360
    implicitHeight: 92
    opacity: root.usable ? 1 : 0.42

    SettingsIcon {
        visible: root.iconKey !== ""
        anchors.verticalCenter: label.verticalCenter
        name: root.iconKey
        size: 18
        color: root.fg
        accentColor: root.kit?.accent ?? "#d71921"
    }
    GlyphLabel {
        id: label

        x: root.iconKey === "" ? 0 : 30
        y: 14
        width: number.x - x - 16
        text: String(root.control?.label ?? "")
        elide: Text.ElideRight
        color: area.activeFocus || area.containsMouse ? root.fg : root.grey
    }
    GlyphNum {
        id: number

        anchors.right: rail.right
        anchors.verticalCenter: label.verticalCenter
        px: 30
        text: String(root.control?.valueLabel ?? "")
        color: root.fg
    }
    Item {
        id: rail

        readonly property real pitch: 15
        readonly property int count: Math.max(12, Math.floor((width - 8) / pitch) + 1)
        readonly property int head: Math.round(root.value * (rail.count - 1))

        y: 46
        width: Math.min(root.width, 760)
        height: 32

        Repeater {
            model: rail.count

            Rectangle {
                required property int index
                readonly property bool isHead: index === rail.head

                x: 4 + index * (rail.width - 8) / (rail.count - 1) - width / 2
                anchors.verticalCenter: parent.verticalCenter
                width: isHead ? (area.pressed ? 20 : 16) : 8
                height: width
                radius: width / 2
                color: index <= rail.head ? root.fg : root.off
            }
        }
        Tap {
            id: area

            function follow(x: real): void {
                root.move((x - 4) / (width - 8));
            }

            anchors.fill: parent
            presses: false
            preventStealing: true
            ringRadius: 16
            out: 6
            enabled: root.usable
            cursorShape: Qt.PointingHandCursor
            Keys.onLeftPressed: root.move(root.value - 0.05)
            Keys.onRightPressed: root.move(root.value + 0.05)
            onPressed: mouse => area.follow(mouse.x)
            onPositionChanged: mouse => {
                if (area.pressed)
                    area.follow(mouse.x);
            }
        }
    }
}
