// SPDX-License-Identifier: GPL-3.0-or-later
// All services at once, a dot for each: lit runs, ring stands still, red needs help.
// What the search and the groups leave out goes dark.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "parts" as Parts

Item {
    id: root

    property var ui: null
    readonly property var model: ui.model
    readonly property int pitch: model.services.length > 170 ? 13 : 16
    readonly property int columns: Math.max(1, Math.floor((width + 6) / pitch))
    property string hovered: ""
    readonly property var pointed: model.serviceById[hovered] ?? null
    signal picked(id: string)

    implicitHeight: Math.ceil(ids.values.length / columns) * pitch + 22
    Accessible.role: Accessible.Graphic
    Accessible.name: model.tr("%1 of %2 services run, %3 failed").arg(model.summary.running).arg(model.services.length).arg(model.summary.failed)

    ScriptModel {
        id: ids

        values: {
            const rank = s => root.model.inTrouble(s) ? 0 : s.state === "stopped" ? 2 : 1;
            return [...root.model.services].sort((a, b) => rank(a) - rank(b) || (a.id < b.id ? -1 : 1)).map(s => s.id);
        }
    }

    Repeater {
        model: ids

        Rectangle {
            id: dot

            required property string modelData
            required property int index
            readonly property var s: root.model.serviceById[modelData] ?? null
            readonly property bool trouble: s !== null && root.model.inTrouble(s)
            readonly property bool lit: root.ui.lit[modelData] === true

            x: index % root.columns * root.pitch
            y: Math.floor(index / root.columns) * root.pitch
            width: root.pitch - 6
            height: width
            radius: width / 2
            color: trouble && lit ? root.ui.red : !lit ? root.ui.dotOff : s?.state === "stopped" ? "transparent" : root.ui.text
            border.width: s?.state === "stopped" && lit ? 1 : 0
            border.color: root.ui.dim

            Rectangle {
                visible: dot.modelData === root.hovered || dot.modelData === root.model.selected
                anchors.centerIn: parent
                width: parent.width + 5
                height: width
                radius: width / 2
                color: "transparent"
                border.color: root.ui.text
            }
        }
    }

    Parts.Words {
        anchors.bottom: parent.bottom
        width: parent.width
        ui: root.ui
        size: 11
        mono: true
        color: root.ui.dim
        text: root.pointed ? `${root.pointed.name}, ${root.model.stateText(root.pointed)}` : ""
    }

    MouseArea {
        function at(x: real, y: real): string {
            const column = Math.floor(x / root.pitch);
            return column < root.columns ? ids.values[Math.floor(y / root.pitch) * root.columns + column] ?? "" : "";
        }

        anchors.fill: parent
        anchors.bottomMargin: 20
        hoverEnabled: true
        onPositionChanged: mouse => root.hovered = at(mouse.x, mouse.y)
        onExited: root.hovered = ""
        onClicked: mouse => {
            const id = at(mouse.x, mouse.y);
            if (id)
                root.picked(id);
        }
    }
}
