// SPDX-License-Identifier: GPL-3.0-or-later
// Game Bar (Windows+G). The real one, from its captures: the screen gets darker, a bar of 48 px at the
// top in the middle with one button per box, the time and the settings; boxes stand free on the
// screen, each with a title bar (icon, name, close): Capture top left, Audio below it, Performance at
// the right. Boxes can be dragged by the title. Escape, a click beside them or Windows+G closes it.
// Opens and closes by fading in 150 ms, the bar comes down 16 px. OBS adds a box of its own.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.pieces
import "../../../styles/windows"

FocusScope {
    id: root

    required property var panel
    readonly property var services: root.panel.services
    readonly property var capture: root.services.capture
    readonly property var system: root.services.system
    readonly property var audio: root.services.audio
    readonly property var boxes: root.panel.boxesOpen
    readonly property int edge: 40
    readonly property int under: 96
    readonly property bool open: root.panel.open

    function tr(text: string): string {
        return root.panel.tr(text);
    }

    function flip(name: string): void {
        root.panel.boxesOpen = Object.assign({}, root.boxes, { [name]: !root.boxes[name] });
    }

    function below(box: Item): real {
        return box.visible ? box.y + box.height + 16 : root.under;
    }

    function leaveFor(order: var): void {
        const capture = root.capture;
        root.panel.closeAndRun(0, () => order(capture));
    }

    focus: true
    onOpenChanged: {
        leave.running = !root.open;
        arrive.running = root.open;
    }
    Component.onCompleted: {
        root.system.setStatsActive(true);
        root.capture.setGpuActive(true);
        root.forceActiveFocus();
        arrive.start();
    }
    Component.onDestruction: {
        root.system.setStatsActive(false);
        root.capture.setGpuActive(false);
    }
    Keys.onEscapePressed: root.panel.close()

    RecorderChoices {
        id: switches

        services: root.services
    }

    ParallelAnimation {
        id: arrive

        NumberAnimation {
            target: root
            property: "opacity"
            from: 0
            to: 1
            duration: Motion.fading(150)
        }
        NumberAnimation {
            target: bar
            property: "anchors.topMargin"
            from: 8
            to: 24
            duration: Motion.time(250)
            easing.type: Easing.OutCubic
        }
    }

    NumberAnimation {
        id: leave

        target: root
        property: "opacity"
        to: 0
        duration: Motion.fading(120)
        onFinished: root.panel.gone()
    }

    Rectangle {
        anchors.fill: parent
        color: "#80000000"
    }

    MouseArea {
        anchors.fill: parent
        onClicked: root.panel.close()
    }

    WPane {
        id: bar

        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.topMargin: 24
        color: Looks.colors.bg0Base

        contentItem: Item {
            implicitWidth: buttons.implicitWidth
            implicitHeight: 48

            RowLayout {
                id: buttons

                spacing: 4
                anchors.fill: parent

                Repeater {
                    model: [
                        { name: "capture", icon: "camera", text: "Capture" },
                        { name: "audio", icon: "speaker", text: "Audio" },
                        { name: "performance", icon: "desktop", text: "Performance" },
                        ...(root.capture.hasObs ? [{ name: "obs", icon: "video", text: "OBS" }] : [])
                    ]

                    BarButton {
                        required property var modelData
                        required property int index

                        Layout.leftMargin: index === 0 ? 8 : 0
                        icon.name: modelData.icon
                        tip: root.tr(modelData.text)
                        lit: root.boxes[modelData.name]
                        onClicked: root.flip(modelData.name)
                    }
                }

                WToolbarSeparator {}

                WText {
                    Layout.leftMargin: 8
                    Layout.rightMargin: 8
                    text: root.services.clock.timeText
                    font.pixelSize: 14
                }

                WToolbarSeparator {}

                BarButton {
                    Layout.rightMargin: 8
                    icon.name: "settings"
                    tip: root.tr("Settings")
                    lit: root.boxes.settings
                    onClicked: root.flip("settings")
                }
            }
        }
    }

    GameBox {
        id: captureBox

        visible: root.boxes.capture
        icon: "camera"
        title: root.tr("Capture")
        onShut: root.flip("capture")
        x: root.edge
        y: root.under
        width: 340

        RowLayout {
            width: parent.width
            spacing: 8

            Round {
                icon.name: "camera"
                tip: root.tr("Take screenshot")
                onClicked: root.leaveFor(capture => capture.screenshot("screen"))
            }
            Round {
                icon.name: "history"
                enabled: root.capture.replaying
                tip: root.tr("Record last 30 sec (Win+Alt+G)")
                onClicked: root.capture.saveReplay()
            }
            Round {
                icon.name: root.capture.recording ? "stop-filled" : "record-filled"
                tint: root.capture.recorder !== "" ? Looks.colors.danger : Looks.colors.subfg
                enabled: root.capture.recorder !== ""
                tip: root.capture.recording ? root.tr("Stop recording") : root.tr("Start recording (Win+Alt+R)")
                onClicked: {
                    if (root.capture.recording)
                        root.capture.stopRecording();
                    else
                        root.leaveFor(capture => capture.record(false, false));
                }
            }
            Round {
                icon.name: root.capture.mic ? "mic-on" : "mic-off"
                lit: root.capture.mic
                tip: root.capture.mic ? root.tr("Turn off mic while recording") : root.tr("Turn on mic while recording")
                onClicked: root.capture.set("mic", !root.capture.mic)
            }
        }

        // What records the screen now, each with its own stop
        Repeater {
            model: root.capture.marks.length

            RowLayout {
                id: mark

                required property int index
                readonly property var now: root.capture.marks[mark.index] ?? null

                width: parent.width
                spacing: 10

                Rectangle {
                    implicitWidth: 10
                    implicitHeight: 10
                    radius: 5
                    color: Looks.colors.danger
                }
                WText {
                    Layout.fillWidth: true
                    text: mark.now?.name ?? ""
                    elide: Text.ElideRight
                    font.pixelSize: 14
                }
                WText {
                    text: mark.now?.time ?? ""
                    font.pixelSize: 14
                    color: Looks.colors.subfg
                }
                WBorderedButton {
                    text: root.tr("Stop")
                    onClicked: mark.now?.stop()
                }
            }
        }

        SwitchLine {
            choice: switches.all.replay
        }

        WText {
            width: parent.width
            visible: root.capture.recorder === ""
            wrapMode: Text.WordWrap
            color: Looks.colors.subfg
            text: root.tr("Needs wf-recorder or gpu-screen-recorder")
        }

        LinkText {
            text: root.tr("See my captures")
            onClicked: {
                root.panel.close();
                root.capture.openFolder();
            }
        }
    }

    GameBox {
        visible: root.boxes.audio
        icon: "speaker"
        title: root.tr("Audio")
        onShut: root.flip("audio")
        x: root.edge
        y: root.below(captureBox)
        width: 340

        VolumeLine {
            width: parent.width
            text: root.tr("System volume")
            icon: root.audio.muted ? "speaker-mute" : "speaker"
            value: root.audio.volume
            onMuted: root.audio.toggleMute()
            onChanged: v => root.audio.setVolume(v)
        }

        VolumeLine {
            width: parent.width
            text: root.tr("Microphone")
            icon: root.audio.micMuted ? "mic-off" : "mic-on"
            value: root.audio.micVolume
            onMuted: root.audio.toggleMicMute()
            onChanged: v => root.audio.setMicVolume(v)
        }

        Repeater {
            // By number, or a slider would be made anew under the hand that moves it
            model: Math.min(6, root.audio.streams.length)

            VolumeLine {
                required property int index
                readonly property var stream: root.audio.streams[index] ?? null

                width: parent.width
                text: stream?.name ?? ""
                icon: stream?.muted ? "speaker-mute" : "speaker"
                value: stream?.volume ?? 0
                onMuted: root.audio.toggleStreamMute(stream.id)
                onChanged: v => root.audio.setStreamVolume(stream.id, v)
            }
        }
    }

    GameBox {
        id: performanceBox

        visible: root.boxes.performance
        icon: "desktop"
        title: root.tr("Performance")
        onShut: root.flip("performance")
        x: root.width - width - root.edge
        y: root.under
        width: 300

        Meter {
            width: parent.width
            text: "CPU"
            part: root.system.cpuPercent
        }
        Meter {
            width: parent.width
            visible: root.capture.hasGpu
            text: "GPU"
            part: root.capture.gpuPercent
        }
        Meter {
            width: parent.width
            text: "RAM"
            part: root.system.memPercent
        }
        RowLayout {
            width: parent.width

            WText {
                Layout.fillWidth: true
                text: "FPS"
                font.pixelSize: 14
            }
            // Counted by the recorder that keeps the last seconds; nothing else here knows it
            WText {
                text: root.capture.fps >= 0 ? root.capture.fps : "--"
                font.pixelSize: 14
                font.weight: Font.DemiBold
            }
        }
        WText {
            width: parent.width
            visible: root.capture.fps < 0
            wrapMode: Text.WordWrap
            color: Looks.colors.subfg
            text: root.tr("Counted while the last 30 seconds are kept")
        }
    }

    ObsBox {
        visible: root.capture.hasObs && root.boxes.obs
        x: root.width - width - root.edge
        y: root.below(performanceBox)
        width: 300
        panel: root.panel
        choices: switches
        onShut: root.flip("obs")
    }

    GameBox {
        visible: root.boxes.settings
        icon: "settings"
        title: root.tr("Settings")
        onShut: root.flip("settings")
        x: (root.width - width) / 2
        y: root.under
        width: 380

        Repeater {
            model: ["countdown", "sound", "hideNotifications"]

            SwitchLine {
                required property string modelData

                choice: switches.all[modelData]
            }
        }
        WBorderedButton {
            width: parent.width
            visible: root.capture.hasObs
            text: switches.themeNote || root.tr("Use the colors of this style in OBS")
            onClicked: root.capture.obs.chooseTheme()
        }
    }

    component BarButton: WToolbarIconButton {
        id: button

        property bool lit: false

        implicitWidth: 40
        implicitHeight: 36
        size: 18
        colBackground: button.lit ? Looks.colors.bg2Hover : "transparent"

        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            visible: button.lit
            width: 16
            height: 3
            radius: 1.5
            color: Looks.colors.accent
        }
    }

    component Round: WToolbarIconButton {
        id: round

        property bool lit: false

        Layout.fillWidth: true
        implicitHeight: 48
        size: 20
        opacity: round.enabled ? 1 : 0.4
        tint: round.lit ? Looks.colors.accentFg : round.fgColor
        colBackground: round.lit ? Looks.colors.accent : Looks.colors.bg2Base
        colBackgroundHover: round.lit ? Looks.colors.accentHover : Looks.colors.bg2Hover
        border.width: 1
        border.color: Looks.colors.bg2Border
    }

    component LinkText: WText {
        id: link

        signal clicked

        color: Looks.colors.link
        font.pixelSize: 14
        font.underline: linkArea.containsMouse

        MouseArea {
            id: linkArea

            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: link.clicked()
        }
    }

    component Meter: Column {
        id: meter

        property string text: ""
        property real part: 0

        spacing: 6

        RowLayout {
            width: parent.width

            WText {
                Layout.fillWidth: true
                text: meter.text
                font.pixelSize: 14
            }
            WText {
                text: `${Math.round(meter.part * 100)} %`
                font.pixelSize: 14
                font.weight: Font.DemiBold
            }
        }
        Rectangle {
            width: parent.width
            height: 4
            radius: 2
            color: Looks.colors.bg2Border

            Rectangle {
                width: parent.width * Math.max(0, Math.min(1, meter.part))
                height: parent.height
                radius: 2
                color: Looks.colors.accent
            }
        }
    }
}
