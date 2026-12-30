// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import "../kit"

Item {
    id: root

    property var w
    readonly property var media: root.w.services.media
    readonly property bool there: Boolean(root.media?.title)
    readonly property int first: art.visible ? 116 : 24

    Levels {
        id: sound

        count: 32
        wanted: root.w.live && Boolean(root.media?.playing)
    }
    Cut {
        anchors.fill: parent
        corners: [14, 14, 14, 14]
        fill: "#e0010a13"
        line: "#c8aa6e"
        thick: 2
    }
    Cut {
        anchors.fill: parent
        anchors.margins: 5
        corners: [12, 12, 12, 12]
        line: "#785a28"
        thick: 1
    }
    Photo {
        id: art

        visible: root.there && source != ""
        x: 18
        y: 18
        width: 84
        height: 84
        radius: 0
        source: root.media?.artUrl ?? ""
    }
    Ink {
        x: root.first
        y: 14
        width: 418 - x
        face: "gold"
        px: 24
        tone: "#f0e6d2"
        text: root.there ? root.media.title : root.w.tr("Nothing is playing")
    }
    Ink {
        x: root.first
        y: 44
        width: 418 - x
        face: "gold"
        px: 16
        tone: "#c8aa6e"
        text: root.media?.artist ?? ""
    }
    Repeater {
        model: 32

        delegate: Rectangle {
            required property int index
            readonly property real step: (418 - root.first) / 32

            x: root.first + index * step
            width: step - 3
            height: Math.max(2, 32 * Math.min(1, (Number(sound.values[index]) || 0) / 100))
            y: 102 - height
            color: "#0ac8b9"
        }
    }
    MouseArea {
        anchors.fill: parent
        enabled: root.there
        cursorShape: Qt.PointingHandCursor
        onClicked: root.media.playPause()
    }
}
