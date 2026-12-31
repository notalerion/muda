// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtMultimedia

Item {
    id: root

    property var look: null
    property var skin: ({})
    property var shown: ({})
    property url source
    property size room
    readonly property size natural: {
        if (player.mediaStatus < MediaPlayer.LoadedMedia)
            return Qt.size(0, 0);
        if (!player.hasVideo)
            return Qt.size(460, 320 + bar.height);
        const size = player.metaData.value(MediaMetaData.Resolution);
        return size && size.width > 0 ? Qt.size(size.width, size.height + bar.height) : Qt.size(1280, 720 + bar.height);
    }

    signal failed

    MediaPlayer {
        id: player

        source: root.source
        autoPlay: true
        videoOutput: picture
        audioOutput: AudioOutput {}
        onErrorOccurred: root.failed()
    }

    VideoOutput {
        id: picture

        anchors.fill: parent
        anchors.bottomMargin: bar.height
    }

    Facts {
        anchors.centerIn: picture
        visible: !player.hasVideo
        width: parent.width - 48
        look: root.look
        shown: root.shown
    }

    Item {
        id: bar

        anchors.bottom: parent.bottom
        width: parent.width
        height: 48

        Press {
            id: button

            x: 8
            anchors.verticalCenter: parent.verticalCenter
            look: root.look
            skin: root.skin
            signSize: 16
            name: player.playbackState === MediaPlayer.PlayingState ? "pause" : "play"
            onPressed: player.playbackState === MediaPlayer.PlayingState ? player.pause() : player.play()
        }

        Rectangle {
            id: track

            anchors.left: button.right
            anchors.right: parent.right
            anchors.leftMargin: 12
            anchors.rightMargin: 20
            anchors.verticalCenter: parent.verticalCenter
            height: 4
            radius: 2
            color: root.look.control

            Rectangle {
                height: parent.height
                radius: parent.radius
                width: player.duration > 0 ? parent.width * player.position / player.duration : 0
                color: root.look.accentColor
            }

            MouseArea {
                anchors.fill: parent
                anchors.margins: -12
                onPressed: event => player.position = player.duration * Math.max(0, Math.min(1, (event.x - 12) / track.width))
            }
        }
    }
}
