// SPDX-License-Identifier: GPL-3.0-or-later
// The picture of the song is painted from below while it plays; what is still to come is a drawing (kit/shaders/hex-cover.frag)
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell.Services.Mpris
import "../kit"

Item {
    id: root

    property var w
    readonly property var media: root.w.services.media
    readonly property bool there: Boolean(root.media?.title)
    readonly property bool playing: root.there && Boolean(root.media?.playing)

    // How far the song is, 0 to 1; a player that does not say: all of it
    readonly property var player: root.there ? Mpris.players.values.find(p => p.trackTitle === root.media.title) ?? null : null
    property real done: 1

    Timer {
        running: root.w.live && root.there
        triggeredOnStart: true
        repeat: root.playing
        interval: 3000
        onTriggered: root.done = root.player?.positionSupported && root.player.length > 0 ? Math.min(1, root.player.position / root.player.length) : 1
    }
    Connections {
        target: root.media

        function onTitleChanged(): void {
            root.done = root.player?.positionSupported ? 0 : 1;
        }
    }
    Levels {
        id: sound

        count: 32
        wanted: root.w.live && root.playing
    }
    FontLoader {
        id: letters

        source: Qt.resolvedUrl("../kit/fonts/Marcellus-Regular.ttf")
    }
    Photo {
        id: art

        visible: root.there && source != ""
        x: 24
        y: 22
        width: 112
        height: 112
        radius: 0
        source: root.media?.artUrl ?? ""
        layer.enabled: true
        layer.smooth: true
        layer.textureSize: Qt.size(224, 224)
        layer.effect: ShaderEffect {
            property vector2d size: Qt.vector2d(art.width, art.height)
            property real done: root.done
            property real drawing: plate.drawing

            fragmentShader: Qt.resolvedUrl("../kit/shaders/hex-cover.frag.qsb")
        }
    }
    Forge {
        id: plate

        property real filled: art.visible && art.ready ? 1 : 0
        property real awake: root.playing ? 1 : 0

        anchors.fill: parent
        w: root.w
        kind: "music"
    }
    Forge {
        function part(from: int): var {
            const v = Array.from({ length: 16 }, (_, i) => Math.min(1, (Number(sound.values[from + i]) || 0) / 100));
            return Qt.matrix4x4(...v);
        }

        property var low: part(0)
        property var high: part(16)

        x: 187
        y: 87
        width: 256
        height: 36
        w: root.w
        still: true
        kind: "bars"
    }
    Ink {
        x: 180
        y: 24
        width: 262
        height: 30
        verticalAlignment: Text.AlignVCenter
        font: ({ family: letters.font.family, pixelSize: 23 })
        fontSizeMode: Text.Fit
        minimumPixelSize: 12
        wrapMode: Text.Wrap
        maximumLineCount: 2
        lineHeight: 0.9
        tone: "#fff0c4"
        style: Text.Raised
        styleColor: "#050a18"
        text: root.there ? root.media.title : root.w.tr("Nothing is playing")
    }
    Ink {
        x: 181
        y: 54
        width: 262
        height: 22
        verticalAlignment: Text.AlignVCenter
        font: ({ family: letters.font.family, pixelSize: 15, letterSpacing: 0.8 })
        fontSizeMode: Text.HorizontalFit
        minimumPixelSize: 10
        tone: "#e0bd74"
        style: Text.Raised
        styleColor: "#050a18"
        text: root.media?.artist ?? ""
    }
    MouseArea {
        anchors.fill: parent
        enabled: root.there
        cursorShape: Qt.PointingHandCursor
        onClicked: root.media.playPause()
    }
}
