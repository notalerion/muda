// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import "../kit"

Item {
    id: root

    property var w
    readonly property var media: root.w.services.media
    readonly property bool there: Boolean(root.media?.title)

    PixPanel {
        anchors.fill: parent
        ground: "#212121"
        light: "#555555"
        dark: "#101010"
    }
    PixArt {
        x: 8
        y: 8
        width: 16
        height: 16
        name: ["record-13", "record-cat", "record-blocks"][String(root.media?.title ?? "").length % 3]
    }
    Pix {
        x: 30
        y: root.there ? 7 : 12
        w: root.w
        room: root.there ? 82 : 122
        tone: "#ffff55"
        text: root.there ? root.media.title : root.w.tr("Nothing is playing")
    }
    Pix {
        visible: root.there
        x: 30
        y: 18
        w: root.w
        room: 82
        tone: "#aaaaaa"
        text: root.media?.artist ?? ""
    }

    component Key: Item {
        id: key

        property string icon
        property bool back: false
        property bool bar: false
        signal clicked

        width: 12
        height: 14

        Rectangle {
            anchors.fill: parent
            color: "#000000"
        }
        Rectangle {
            x: 1
            y: 1
            width: 10
            height: 12
            color: hand.containsMouse ? "#7886c9" : "#6f6f6f"
        }
        Image {
            x: 2
            y: 3
            width: 8
            height: 8
            mirror: key.back
            source: Qt.resolvedUrl(`../kit/pixel/${key.icon}.svg`)
            sourceSize: Qt.size(24 * Math.max(1, Math.round(root.w.unit / 3)), 24 * Math.max(1, Math.round(root.w.unit / 3)))
            smooth: false
        }
        Rectangle {
            visible: key.bar
            x: key.back ? 2 : 9
            y: 3
            width: 1
            height: 8
            color: "#ffffff"
        }
        MouseArea {
            id: hand

            anchors.fill: parent
            hoverEnabled: true
            onClicked: key.clicked()
        }
    }

    Row {
        visible: root.there
        x: 116
        y: 9
        spacing: 1

        Key {
            icon: "play"
            back: true
            bar: true
            onClicked: root.media.previous()
        }
        Key {
            icon: root.media?.playing ? "pause" : "play"
            onClicked: root.media.playPause()
        }
        Key {
            icon: "play"
            bar: true
            onClicked: root.media.next()
        }
    }
}
