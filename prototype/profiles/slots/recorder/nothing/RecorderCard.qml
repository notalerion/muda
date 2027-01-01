// SPDX-License-Identifier: GPL-3.0-or-later
// From: Surface.qml beside it, where it was the card
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.pieces
import "../../../styles/nothing"
import "../../../styles/nothing/glyph"

Rectangle {
    id: root

    required property var panel
    readonly property var services: root.panel.services
    readonly property var capture: root.services.capture
    readonly property var obs: root.capture.obs

    width: 420
    height: rows.implicitHeight + 48
    radius: 28
    color: Theme.s1
    border.width: 1
    border.color: Theme.s3
    focus: true
    Component.onCompleted: root.forceActiveFocus()
    Keys.onEscapePressed: root.panel.close()

    function tr(text: string): string {
        return root.panel.tr(text);
    }

    RecorderChoices {
        id: choices

        panel: root.panel
    }

    Reads {
        of: root.capture
        by: "setGpuActive"
    }
    Reads {
        of: root.services.system
        by: "setStatsActive"
    }

    MouseArea {
        anchors.fill: parent
    }

    ColumnLayout {
        id: rows

        x: 24
        y: 24
        width: parent.width - 48
        spacing: 16

        RowLayout {
            Layout.fillWidth: true

            GlyphLabel {
                Layout.fillWidth: true
                text: root.tr("Recorder")
                color: Theme.fg
                px: 13
            }
            GlyphLabel {
                text: root.capture.recording ? root.capture.recordTime : root.capture.useObs ? "OBS" : ""
                color: root.capture.recording ? Theme.red : Theme.grey
                px: 13
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Repeater {
                model: ["screen", "area", "pause", "mic", "sound"]

                Tile {}
            }
        }

        // What records the screen now, each with its own stop
        Repeater {
            model: root.capture.marks.length

            RowLayout {
                id: mark

                required property int index
                readonly property var now: root.capture.marks[mark.index] ?? null

                Layout.fillWidth: true
                spacing: 10

                Rectangle {
                    implicitWidth: 8
                    implicitHeight: 8
                    radius: 4
                    color: Theme.red
                }
                GlyphLabel {
                    Layout.fillWidth: true
                    text: mark.now?.name ?? ""
                    elide: Text.ElideRight
                    color: Theme.fg
                }
                Word {
                    text: root.tr("Stop")
                    onClicked: mark.now?.stop()
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 16

            Repeater {
                model: [["CPU", root.services.system, "cpuPercent"], ...(root.capture.hasGpu ? [["GPU", root.capture, "gpuPercent"]] : []), ["RAM", root.services.system, "memPercent"]]

                ColumnLayout {
                    id: meter

                    required property var modelData
                    readonly property real part: meter.modelData[1][meter.modelData[2]]

                    Layout.fillWidth: true
                    spacing: 6

                    GlyphLabel {
                        text: `${meter.modelData[0]} ${Math.round(meter.part * 100)}`
                        color: Theme.grey
                        px: 11
                    }
                    DotBar {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 6
                        spacing: 3
                        f: meter.part
                        on: Theme.fg
                        off: Theme.s3
                    }
                }
            }
        }

        Rule {}

        Choice {
            modelData: "replay"
        }
        Word {
            visible: root.capture.replaying
            text: root.tr("Save the last 30 seconds")
            onClicked: root.capture.saveReplay()
        }
        Repeater {
            model: ["countdown", "hideNotifications"]

            Choice {}
        }

        Rule {
            visible: root.capture.hasObs
        }

        Choice {
            modelData: "wantsObs"
        }
        GlyphLabel {
            Layout.fillWidth: true
            visible: text !== ""
            wrapMode: Text.WordWrap
            color: Theme.grey
            px: 11
            text: choices.obsNote
        }
        Repeater {
            model: ["stream", "camera"]

            Choice {}
        }
        Flow {
            Layout.fillWidth: true
            visible: root.obs.scenes.length > 0
            spacing: 6

            Repeater {
                model: root.obs.scenes.slice(0, 8)

                Rectangle {
                    id: scene

                    required property string modelData
                    readonly property bool now: scene.modelData === root.obs.scene

                    width: Math.min(sceneName.implicitWidth, 200) + 24
                    height: 32
                    radius: 16
                    color: scene.now ? Theme.fg : Theme.s3

                    GlyphLabel {
                        id: sceneName

                        anchors.centerIn: parent
                        width: Math.min(implicitWidth, 200)
                        elide: Text.ElideRight
                        text: scene.modelData
                        px: 11
                        color: scene.now ? Theme.ink : Theme.fg
                    }
                    MouseArea {
                        anchors.fill: parent
                        onClicked: root.obs.order("scene", scene.modelData)
                    }
                }
            }
        }

        Flow {
            Layout.fillWidth: true
            spacing: 20

            Repeater {
                model: ["folder", "obs", "profile", "theme"]

                Word {
                    required property string modelData
                    readonly property var link: choices.links[modelData]

                    visible: link.there
                    text: link.text
                    onClicked: link.press()
                }
            }
        }
    }

    component Rule: Rectangle {
        Layout.fillWidth: true
        implicitHeight: 1
        color: Theme.s3
    }

    component Tile: Rectangle {
        id: tile

        required property string modelData
        readonly property var what: choices.keys[tile.modelData]
        readonly property bool lit: tile.what.on && tile.modelData !== "screen"

        visible: tile.what.there
        enabled: tile.what.can
        Layout.fillWidth: true
        implicitHeight: 76
        radius: 20
        opacity: tile.enabled ? 1 : 0.4
        color: tile.lit ? Theme.fg : tileArea.containsMouse ? Theme.s3 : Theme.s2

        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            y: 18
            visible: tile.modelData === "screen"
            width: 18
            height: 18
            radius: root.capture.recording ? 3 : 9
            color: Theme.red
        }
        PauseMark {
            anchors.horizontalCenter: parent.horizontalCenter
            y: 18
            visible: tile.modelData === "pause"
            paused: root.capture.paused
            ink: Theme.fg
        }
        DotIcon {
            anchors.horizontalCenter: parent.horizontalCenter
            y: 16
            visible: !["screen", "pause"].includes(tile.modelData)
            name: !visible ? "" : tile.modelData === "area" ? "expand_content" : tile.what.icon
            size: 22
            color: tile.lit ? Theme.ink : Theme.fg
        }
        GlyphLabel {
            anchors.horizontalCenter: parent.horizontalCenter
            y: 50
            text: tile.what.text
            px: 9
            color: tile.lit ? Theme.ink : Theme.grey
        }
        MouseArea {
            id: tileArea

            anchors.fill: parent
            hoverEnabled: true
            onClicked: tile.what.press()
        }
    }

    component Word: GlyphLabel {
        id: word

        signal clicked

        color: wordArea.containsMouse ? Theme.fg : Theme.grey
        font.underline: true

        MouseArea {
            id: wordArea

            anchors.fill: parent
            anchors.margins: -4
            hoverEnabled: true
            onClicked: word.clicked()
        }
    }

    component Choice: RowLayout {
        id: choice

        required property string modelData
        readonly property var what: choices.all[choice.modelData]

        Layout.fillWidth: true
        visible: choice.what.there
        enabled: choice.what.can
        opacity: choice.enabled ? 1 : 0.4

        GlyphLabel {
            Layout.fillWidth: true
            text: choice.what.text
            elide: Text.ElideRight
            color: Theme.fg
            px: 11
        }
        Rectangle {
            implicitWidth: 40
            implicitHeight: 22
            radius: 11
            color: choice.what.on ? Theme.fg : Theme.s3

            Rectangle {
                x: choice.what.on ? 21 : 3
                y: 3
                width: 16
                height: 16
                radius: 8
                color: choice.what.on ? Theme.accent : Theme.grey

                Behavior on x {
                    NumberAnimation {
                        duration: Motion.time(120)
                    }
                }
            }
            MouseArea {
                anchors.fill: parent
                onClicked: choice.what.press()
            }
        }
    }
}
