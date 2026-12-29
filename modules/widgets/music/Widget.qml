// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import "../kit"

Item {
    id: root

    property var w
    readonly property var media: root.w.services.media
    readonly property bool there: Boolean(root.media?.title)

    component Keys: Row {
        spacing: 6

        Btn {
            anchors.verticalCenter: parent.verticalCenter
            icon: "skip_previous"
            onClicked: root.media.previous()
        }
        Btn {
            width: 36
            implicitHeight: 32
            main: true
            icon: root.media?.playing ? "pause" : "play_arrow"
            onClicked: root.media.playPause()
        }
        Btn {
            anchors.verticalCenter: parent.verticalCenter
            icon: "skip_next"
            onClicked: root.media.next()
        }
    }

    Photo {
        id: art

        visible: root.there
        width: root.w.small ? parent.height : 150
        height: width
        x: root.w.small ? 0 : (parent.width - width) / 2
        source: root.media?.artUrl ?? ""

        Glyph {
            anchors.centerIn: parent
            visible: !art.ready
            name: "music_note"
            size: 28
            color: root.w.look.sub
        }
    }

    Column {
        visible: root.there
        x: root.w.small ? art.width + 12 : 0
        y: root.w.small ? 0 : art.height + 10
        width: parent.width - x
        spacing: 2

        Txt {
            width: parent.width
            horizontalAlignment: root.w.small ? Text.AlignLeft : Text.AlignHCenter
            strong: true
            font.pixelSize: 14
            text: root.media?.title ?? ""
        }
        Txt {
            width: parent.width
            horizontalAlignment: root.w.small ? Text.AlignLeft : Text.AlignHCenter
            sub: true
            text: root.media?.artist ?? ""
        }
        Item {
            width: 1
            height: 4
        }
        Keys {
            anchors.horizontalCenter: root.w.small ? undefined : parent.horizontalCenter
        }
    }

    Empty {
        visible: !root.there
        icon: "music_note"
        text: root.w.tr("Nothing is playing")
    }
}
