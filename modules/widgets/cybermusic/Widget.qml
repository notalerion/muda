// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import "../kit"

Item {
    id: root

    property var w
    readonly property var media: root.w.services.media
    readonly property bool there: Boolean(root.media?.title)
    readonly property int first: root.there && art.source != "" ? 126 : 20

    Night {
        id: night

        tone: root.w.settings.tone ?? "cyan"
    }
    Levels {
        id: sound

        count: 40
        wanted: root.w.live && Boolean(root.media?.playing)
    }

    Cut {
        anchors.fill: parent
        corners: [20, 0, 20, 0]
        fill: night.ground
        line: night.main
    }
    Photo {
        id: art

        visible: root.there && source != ""
        x: 20
        y: 20
        width: 90
        height: 90
        radius: 0
        source: root.media?.artUrl ?? ""
    }
    Rectangle {
        visible: art.visible
        x: 20
        y: 112
        width: 90
        height: 3
        color: night.second
    }
    Ink {
        x: root.first
        y: 12
        width: 440 - x
        face: "tech"
        px: 28
        text: (root.there ? root.media.title : root.w.tr("Nothing is playing")).toUpperCase()
    }
    Ink {
        x: root.first
        y: 44
        width: 440 - x
        face: "tech"
        px: 18
        strong: false
        tone: night.main
        text: root.media?.artist ?? ""
    }
    Repeater {
        model: 40

        delegate: Rectangle {
            required property int index
            readonly property real step: (440 - root.first) / 40

            x: root.first + index * step
            width: step - 2
            height: Math.max(2, 40 * Math.min(1, (Number(sound.values[index]) || 0) / 100))
            y: 114 - height
            color: index % 10 === 9 ? night.second : night.main
        }
    }
    MouseArea {
        anchors.fill: parent
        enabled: root.there
        cursorShape: Qt.PointingHandCursor
        onClicked: root.media.playPause()
    }
}
