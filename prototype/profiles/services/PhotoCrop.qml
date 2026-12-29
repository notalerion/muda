// SPDX-License-Identifier: GPL-3.0-or-later
// A picture in a round frame, to move with the mouse and to zoom with the wheel. No look of its own.
// Same file in shell/profiles/services and prototype/profiles/services.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import Quickshell

Item {
    id: root

    property string source: ""
    property real zoom: 1
    readonly property real maxZoom: 5
    readonly property bool ready: picture.status === Image.Ready
    readonly property bool failed: picture.status === Image.Error
    // Outside of the circle
    property color shade: "#99000000"

    // The middle of the frame in the picture, from 0 to 1
    property real middleX: 0.5
    property real middleY: 0.5

    implicitWidth: 260
    implicitHeight: 260

    onSourceChanged: {
        root.zoom = 1;
        root.middleX = 0.5;
        root.middleY = 0.5;
    }
    onZoomChanged: root.move(0, 0)

    // The frame never leaves the picture
    function move(dx: real, dy: real): void {
        if (picture.width <= 0 || picture.height <= 0)
            return;
        const edgeX = frame.width / picture.width / 2;
        const edgeY = frame.height / picture.height / 2;
        root.middleX = Math.max(edgeX, Math.min(1 - edgeX, root.middleX - dx / picture.width));
        root.middleY = Math.max(edgeY, Math.min(1 - edgeY, root.middleY - dy / picture.height));
    }

    // done(file), "" when it could not be saved
    function save(done: var): void {
        const file = `${Quickshell.env("XDG_RUNTIME_DIR") || "/tmp"}/muda-account-picture.png`;
        if (!frame.grabToImage(result => done(result.saveToFile(file) ? file : ""), Qt.size(448, 448)))
            done("");
    }

    Item {
        id: frame

        anchors.fill: parent
        clip: true

        Image {
            id: picture

            readonly property real fit: implicitWidth > 0 ? Math.max(frame.width / implicitWidth, frame.height / implicitHeight) : 1

            source: root.source
            autoTransform: true
            asynchronous: true
            cache: false
            // Enough for the zoom, whatever the camera makes
            sourceSize: Qt.size(2400, 2400)
            fillMode: Image.Stretch
            width: implicitWidth * fit * root.zoom
            height: implicitHeight * fit * root.zoom
            x: frame.width / 2 - root.middleX * width
            y: frame.height / 2 - root.middleY * height
            onStatusChanged: {
                if (status === Image.Ready)
                    root.move(0, 0);
            }
        }
    }

    // Beside the frame, so that it is not in the saved picture
    Rectangle {
        id: veil

        anchors.fill: parent
        color: root.shade
        visible: false
        layer.enabled: true
    }
    Item {
        id: hole

        anchors.fill: parent
        visible: false
        layer.enabled: true

        Rectangle {
            anchors.fill: parent
            radius: width / 2
        }
    }
    MultiEffect {
        anchors.fill: parent
        source: veil
        maskEnabled: true
        maskInverted: true
        maskSource: hole
    }
    Rectangle {
        anchors.fill: parent
        radius: width / 2
        color: "transparent"
        border.width: 2
        border.color: "#ffffff"
    }

    MouseArea {
        property real lastX
        property real lastY

        anchors.fill: parent
        cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
        onPressed: mouse => {
            lastX = mouse.x;
            lastY = mouse.y;
        }
        onPositionChanged: mouse => {
            root.move(mouse.x - lastX, mouse.y - lastY);
            lastX = mouse.x;
            lastY = mouse.y;
        }
        onWheel: wheel => root.zoom = Math.max(1, Math.min(root.maxZoom, root.zoom * Math.pow(1.0015, wheel.angleDelta.y)))
    }
}
