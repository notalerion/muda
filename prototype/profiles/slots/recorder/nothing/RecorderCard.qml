// SPDX-License-Identifier: GPL-3.0-or-later
// From: Surface.qml beside it, where it was the card
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.pieces
import "../../../styles/nothing"

Rectangle {
    id: root

    required property var panel
    required property var theme
    readonly property var services: root.panel.services
    readonly property var capture: root.services.capture
    readonly property var obs: root.capture.obs

    width: 420
    height: rows.implicitHeight + 48
    radius: 28
    color: root.theme.s1
    border.width: 1
    border.color: root.theme.s3
    focus: true
    Component.onCompleted: {
        root.forceActiveFocus();
        root.capture.setGpuActive(true);
        root.services.system.setStatsActive(true);
    }
    Component.onDestruction: {
        root.capture.setGpuActive(false);
        root.services.system.setStatsActive(false);
    }
    Keys.onEscapePressed: root.panel.close()

    function record(region: bool): void {
        root.capture.recordSoon(region);
        root.panel.close();
    }

    function tr(text: string): string {
        return root.panel.tr(text);
    }

    RecorderChoices {
        id: choices

        services: root.services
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
                color: root.theme.fg
                px: 13
            }
            GlyphLabel {
                text: root.capture.recording ? root.capture.recordTime : root.capture.useObs ? "OBS" : ""
                color: root.capture.recording ? root.theme.danger : root.theme.grey
                px: 13
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Tile {
                text: root.capture.recording ? root.tr("Stop") : root.tr("Screen")
                enabled: root.capture.recorder !== ""
                onClicked: {
                    if (root.capture.recording)
                        root.capture.stopRecording();
                    else
                        root.record(false);
                }

                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 18
                    width: 18
                    height: 18
                    radius: root.capture.recording ? 3 : 9
                    color: root.theme.danger
                }
            }
            Tile {
                visible: !root.capture.recording && !root.capture.useObs
                text: root.tr("Area")
                enabled: root.capture.recorder !== ""
                onClicked: root.record(true)
                sign: "expand_content"
            }
            Tile {
                visible: root.capture.recording && root.capture.canPause
                text: root.capture.paused ? root.tr("Resume") : root.tr("Pause")
                onClicked: root.capture.togglePause()

                PauseMark {
                    paused: root.capture.paused
                    ink: root.theme.fg
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 18
                }
            }
            Tile {
                text: root.tr("Microphone")
                lit: root.capture.mic
                onClicked: root.capture.set("mic", !root.capture.mic)
                sign: root.capture.mic ? "mic" : "mic_off"
            }
            Tile {
                text: root.tr("Sound")
                lit: root.capture.sound
                onClicked: root.capture.set("sound", !root.capture.sound)
                sign: root.capture.sound ? "volume_up" : "volume_off"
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
                    color: root.theme.danger
                }
                GlyphLabel {
                    Layout.fillWidth: true
                    text: mark.now?.name ?? ""
                    elide: Text.ElideRight
                    color: root.theme.fg
                }
                Word {
                    text: root.tr("Stop")
                    onClicked: mark.now?.stop()
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            // Caelestia itself has them in its dashboard
            visible: root.services.system.memPercent > 0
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
                        color: root.theme.grey
                        px: 11
                    }
                    GlyphSegments {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 6
                        count: 12
                        value: meter.part
                        onColor: root.theme.fg
                        offColor: root.theme.s3
                    }
                }
            }
        }

        Rule {}

        Choice {
            what: choices.all.replay
        }
        Word {
            visible: root.capture.replaying
            text: root.tr("Save the last 30 seconds")
            onClicked: root.capture.saveReplay()
        }
        Choice {
            what: choices.all.countdown
        }
        Choice {
            what: choices.all.hideNotifications
        }

        Rule {
            visible: root.capture.hasObs
        }

        Choice {
            what: choices.all.wantsObs
        }
        GlyphLabel {
            Layout.fillWidth: true
            visible: text !== ""
            wrapMode: Text.WordWrap
            color: root.theme.grey
            px: 11
            text: choices.obsNote
        }
        Choice {
            what: choices.all.stream
        }
        Choice {
            what: choices.all.camera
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
                    color: scene.now ? root.theme.fg : root.theme.s3

                    GlyphLabel {
                        id: sceneName

                        anchors.centerIn: parent
                        width: Math.min(implicitWidth, 200)
                        elide: Text.ElideRight
                        text: scene.modelData
                        px: 11
                        color: scene.now ? root.theme.ink : root.theme.fg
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

            Word {
                text: root.tr("Recordings")
                onClicked: {
                    root.panel.close();
                    root.capture.openFolder();
                }
            }
            Word {
                visible: root.capture.hasObs && !root.obs.connected
                text: root.tr("Open OBS")
                onClicked: {
                    root.panel.close();
                    root.obs.open();
                }
            }
            Word {
                visible: choices.lacksProfile
                text: root.tr("Add a recording profile")
                onClicked: root.obs.order("setup", "")
            }
            Word {
                visible: root.capture.hasObs
                text: choices.themeNote || root.tr("Style colors in OBS")
                onClicked: root.obs.chooseTheme()
            }
        }
    }

    component Rule: Rectangle {
        Layout.fillWidth: true
        implicitHeight: 1
        color: root.theme.s3
    }

    component Tile: Rectangle {
        id: tile

        property string text: ""
        property string sign: ""
        property bool lit: false

        signal clicked

        Layout.fillWidth: true
        implicitHeight: 76
        radius: 20
        opacity: tile.enabled ? 1 : 0.4
        color: tile.lit ? root.theme.fg : tileArea.containsMouse ? root.theme.s3 : root.theme.s2

        DotIcon {
            anchors.horizontalCenter: parent.horizontalCenter
            y: 16
            visible: tile.sign !== ""
            name: tile.sign
            size: 22
            color: tile.lit ? root.theme.ink : root.theme.fg
        }
        GlyphLabel {
            anchors.horizontalCenter: parent.horizontalCenter
            y: 50
            text: tile.text
            px: 9
            color: tile.lit ? root.theme.ink : root.theme.grey
        }
        MouseArea {
            id: tileArea

            anchors.fill: parent
            hoverEnabled: true
            onClicked: tile.clicked()
        }
    }

    component Word: GlyphLabel {
        id: word

        signal clicked

        color: wordArea.containsMouse ? root.theme.fg : root.theme.grey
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

        required property var what

        Layout.fillWidth: true
        visible: choice.what.there
        enabled: choice.what.can
        opacity: choice.enabled ? 1 : 0.4

        GlyphLabel {
            Layout.fillWidth: true
            text: choice.what.text
            elide: Text.ElideRight
            color: root.theme.fg
            px: 11
        }
        Rectangle {
            implicitWidth: 40
            implicitHeight: 22
            radius: 11
            color: choice.what.on ? root.theme.fg : root.theme.s3

            Rectangle {
                x: choice.what.on ? 21 : 3
                y: 3
                width: 16
                height: 16
                radius: 8
                color: choice.what.on ? root.theme.accent : root.theme.grey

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
