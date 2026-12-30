// SPDX-License-Identifier: GPL-3.0-or-later
// From: upstream/glyph-rice/config/quickshell/glyph/home/Home.qml
import QtQuick
import "../kit"
import "../kit/dot" as Dot

Dot.Plate {
    id: root

    property var w
    readonly property color ink: root.w.look.fg
    readonly property var media: root.w.services.media
    readonly property bool there: Boolean(root.media?.title)
    readonly property real length: root.there ? root.media.length ?? 0 : 0
    readonly property int pieces: 24
    property real at: 0

    function look(): void {
        root.at = root.length > 0 ? root.media.position() / root.length : 0;
    }

    span: 2
    onLengthChanged: root.look()

    Timer {
        running: root.w.live && root.length > 0 && root.media.playing
        triggeredOnStart: true
        repeat: true
        interval: Math.max(1000, Math.min(10000, root.length * 1000 / root.pieces / 2))
        onTriggered: root.look()
    }

    component Key: Item {
        id: key

        property string sign
        property string hint
        property bool can: true

        signal pressed()

        width: 32
        height: 52
        Accessible.role: Accessible.Button
        Accessible.name: key.hint

        Dot.Sign {
            anchors.centerIn: parent
            text: key.sign
            font.pixelSize: 22
            color: !key.can ? Dot.Face.s3 : area.pressed ? Dot.Face.grey : Dot.Face.fg
            scale: area.containsMouse && key.can ? 1.15 : 1
        }
        MouseArea {
            id: area

            anchors.fill: parent
            enabled: key.can
            hoverEnabled: true
            onClicked: key.pressed()
        }
    }

    Dot.Art {
        id: art

        x: 28
        anchors.verticalCenter: parent.verticalCenter
        width: 164
        height: 164
        step: 6
        url: root.media?.artUrl ?? ""
    }

    Column {
        anchors { left: art.right; leftMargin: 26; right: parent.right; rightMargin: 28; verticalCenter: parent.verticalCenter }

        Dot.Lb {
            w: root.w
            width: parent.width
            elide: Text.ElideRight
            text: `${root.w.tr("now playing")} · ${root.there && root.media.identity ? root.media.identity : root.w.tr("silence")}`
        }
        Text {
            width: parent.width
            topPadding: 10
            maximumLineCount: 1
            elide: Text.ElideRight
            text: root.there ? root.media.title : root.w.tr("Nothing on")
            textFormat: Text.PlainText
            font { family: Dot.Face.ui; pixelSize: 26; weight: Font.DemiBold }
            color: Dot.Face.fg
        }
        Text {
            width: parent.width
            maximumLineCount: 1
            elide: Text.ElideRight
            text: root.media?.artist ?? ""
            textFormat: Text.PlainText
            font { family: Dot.Face.ui; pixelSize: 15 }
            color: Dot.Face.grey
        }
        Item {
            width: 1
            height: 18
        }
        Dot.Seg {
            width: parent.width
            height: 6
            n: root.pieces
            f: root.at
        }
        Item {
            width: 1
            height: 16
        }
        Row {
            x: -5
            spacing: 17

            Key {
                sign: "\u{F04AE}"
                hint: root.w.tr("Previous")
                can: root.media?.canPrevious === true
                onPressed: root.media.previous()
            }
            Rectangle {
                width: 52
                height: 52
                radius: 26
                color: root.w.look.accent
                opacity: play.pressed ? 0.7 : play.containsMouse ? 0.88 : 1
                Accessible.role: Accessible.Button
                Accessible.name: play.hint

                Dot.Sign {
                    anchors.centerIn: parent
                    text: root.media?.playing ? "\u{F03E4}" : "\u{F040A}"
                    color: root.w.look.accentInk
                    font.pixelSize: 24
                }
                MouseArea {
                    id: play

                    readonly property string hint: root.media?.playing ? root.w.tr("Pause") : root.w.tr("Play")

                    anchors.fill: parent
                    hoverEnabled: true
                    onClicked: root.media?.playPause()
                }
            }
            Key {
                sign: "\u{F04AD}"
                hint: root.w.tr("Next")
                can: root.media?.canNext === true
                onPressed: root.media.next()
            }
        }
    }
}
