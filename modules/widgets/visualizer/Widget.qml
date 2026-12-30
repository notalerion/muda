// SPDX-License-Identifier: GPL-3.0-or-later
// The arrangement of the videos of Monstercat: 63 bars on a line, under them cover, title and artist
pragma ComponentBehavior: Bound

import QtQuick
import "../kit"

Item {
    id: root

    property var w
    readonly property var media: root.w.services.media
    readonly property bool there: Boolean(root.media?.title)
    readonly property string tone: root.w.settings.tone ?? "white"

    Levels {
        id: sound

        count: 63
        wanted: root.w.live && Boolean(root.media?.playing)
    }
    Ink {
        id: tint

        visible: false
        tone: root.tone
    }

    Repeater {
        model: 63

        delegate: Rectangle {
            required property int index

            x: Math.round(index * 760 / 63)
            width: 9
            height: Math.max(2, 138 * Math.min(1, (Number(sound.values[index]) || 0) / 100))
            y: 140 - height
            color: tint.color
        }
    }
    Photo {
        id: art

        visible: root.there && source != ""
        y: 154
        width: visible ? 92 : 0
        height: 92
        radius: 0
        source: root.media?.artUrl ?? ""
    }
    Ink {
        x: art.width > 0 ? 108 : 0
        y: 150
        width: 760 - x
        face: "tall"
        px: 60
        tone: root.tone
        text: (root.there ? root.media.title : root.w.tr("Nothing is playing")).toUpperCase()
    }
    Ink {
        x: art.width > 0 ? 108 : 0
        y: 212
        width: 760 - x
        face: "tall"
        px: 30
        opacity: 0.85
        tone: root.tone
        text: String(root.media?.artist ?? "").toUpperCase()
    }
    MouseArea {
        y: 150
        width: 760
        height: 100
        enabled: root.there
        cursorShape: Qt.PointingHandCursor
        onClicked: root.media.playPause()
    }
}
