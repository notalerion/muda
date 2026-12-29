// SPDX-License-Identifier: GPL-3.0-or-later
// A light in the colours it shows now: a keyboard with its keys, or its parts side by side. Dim while no colour
// is chosen here. Every style gives it its corners and lines.
// Same file in shell/profiles/services and prototype/profiles/services.
pragma ComponentBehavior: Bound

import QtQuick

Item {
    id: root

    property var hardware: null
    property var light: null
    property real radius: 8
    property color off: "#202020"
    property color line: "#30808080"
    property color ink: "white"
    // Parts can be clicked
    property bool pick: false
    property int chosen: -1

    readonly property bool keyboard: root.light?.kind === "keyboard" && (root.hardware?.board.length ?? 0) > 0
    readonly property var look: root.light && root.hardware ? root.hardware.look(root.light.id) : null
    readonly property var colors: root.light && root.hardware ? root.hardware.picture(root.light.id) : []
    readonly property int parts: Math.max(1, root.light?.places.length ?? 0)
    readonly property var boxes: {
        if (root.light?.keys)
            return root.light.places.map(p => p.box);
        return root.keyboard ? root.hardware.board : Array.from({ length: root.parts }, (_, i) => [i / root.parts, 0, 1 / root.parts, 1]);
    }
    readonly property bool lit: root.look !== null && root.look.on && !root.hardware.dark
    readonly property real glow: !root.lit ? 0 : root.look.effect === "" ? 0.2 : 0.35 + 0.65 * root.look.level / 100
    property var watched: null

    signal picked(index: int)

    implicitHeight: root.keyboard || root.light?.keys ? 190 : 60

    onHardwareChanged: root.watch(root.hardware)
    Component.onDestruction: root.watch(null)

    function watch(whom: var): void {
        if (root.watched === whom)
            return;
        root.watched?.watchLights(false);
        root.watched = whom;
        root.watched?.watchLights(true);
    }

    Rectangle {
        id: frame

        anchors.centerIn: parent
        width: root.keyboard ? Math.min(parent.width, parent.height * 2.9) : parent.width
        height: parent.height
        radius: root.radius
        color: root.keyboard ? root.off : "transparent"
        border.width: root.keyboard ? 1 : 0
        border.color: root.line

        Item {
            id: field

            anchors.fill: parent
            anchors.margins: root.keyboard ? 8 : 0

            Repeater {
                model: root.boxes.length

                Rectangle {
                    id: key

                    required property int index
                    readonly property var box: root.boxes[key.index] ?? [0, 0, 0, 0]
                    readonly property int part: root.light?.keys || !root.keyboard ? key.index : Math.min(root.parts - 1, Math.floor((key.box[0] + key.box[2] / 2) * root.parts))
                    readonly property bool marked: root.chosen === key.part
                    readonly property color shine: root.colors[root.colors.length === root.parts ? key.part : Math.floor(key.part * root.colors.length / root.parts)] ?? "white"

                    x: key.box[0] * field.width + 1.5
                    y: key.box[1] * field.height + 1.5
                    width: key.box[2] * field.width - 3
                    height: key.box[3] * field.height - 3
                    visible: width > 0
                    radius: Math.min(root.radius, root.keyboard ? 5 : root.radius)
                    color: root.keyboard ? Qt.tint(root.off, Qt.alpha(key.shine, root.glow * 0.9)) : root.off
                    border.width: key.marked ? 2 : 1
                    border.color: key.marked ? root.ink : root.line

                    Rectangle {
                        anchors.fill: parent
                        anchors.margins: parent.border.width
                        visible: !root.keyboard
                        radius: Math.max(0, parent.radius - anchors.margins)
                        opacity: root.glow
                        color: key.shine
                    }

                    MouseArea {
                        anchors.fill: parent
                        anchors.margins: -1.5
                        enabled: root.pick
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.picked(key.marked ? -1 : key.part)
                    }
                }
            }
        }
    }
}
