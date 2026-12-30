// SPDX-License-Identifier: GPL-3.0-or-later
// From: upstream/glyph-rice/config/quickshell/glyph/quick/Rec.qml (component Choice)
pragma ComponentBehavior: Bound

import QtQuick
import "../../../styles/nothing/glyph"

Item {
    id: root

    property string label
    property var opts: []
    property int cur: -1

    signal picked(int i)

    width: parent?.width ?? 0
    height: 36

    Lb {
        x: 4
        anchors.verticalCenter: parent.verticalCenter
        width: 86
        elide: Text.ElideRight
        text: root.label
        px: 10
    }

    Rectangle {
        id: track

        readonly property real cell: (width - 8) / Math.max(1, root.opts.length)

        x: root.label === "" ? 0 : 96
        width: parent.width - x
        height: parent.height
        radius: height / 2
        color: Theme.surf("quick")
        activeFocusOnTab: true
        border { width: activeFocus ? 2 : 0; color: Theme.fg }
        Keys.onPressed: event => {
            const by = event.key === Qt.Key_Left ? -1 : event.key === Qt.Key_Right ? 1 : 0;
            if (by === 0)
                return;
            event.accepted = true;
            const next = root.cur + by;
            if (next >= 0 && next < root.opts.length)
                root.picked(next);
        }

        Rectangle {
            visible: root.cur >= 0
            x: 4 + track.cell * Math.max(0, root.cur)
            y: 4
            width: track.cell
            height: parent.height - 8
            radius: height / 2
            color: Theme.fg

            Behavior on x { enabled: Theme.moving; NumberAnimation { duration: Theme.t; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.glide } }
        }

        Repeater {
            model: root.opts

            Item {
                id: cell

                required property int index
                required property var modelData

                x: 4 + track.cell * index
                width: track.cell
                height: track.height

                Lb {
                    anchors.centerIn: parent
                    width: Math.min(implicitWidth, parent.width - 8)
                    elide: Text.ElideRight
                    px: 10
                    text: cell.modelData
                    color: root.cur === cell.index ? Theme.ink : Theme.grey
                }

                Tap {
                    activeFocusOnTab: false
                    onTapped: root.picked(cell.index)
                }
            }
        }
    }
}
