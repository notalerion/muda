// SPDX-License-Identifier: GPL-3.0-or-later
// Game Bar (Windows+G). The real one, from its captures: the screen gets darker, a bar of 48 px at the
// top in the middle with one button per box, the time and the settings; boxes stand free on the
// screen, each with a title bar (icon, name, close): Capture top left, Audio below it, Performance at
// the right. Boxes can be dragged by the title. Escape, a click beside them or Windows+G closes it.
// Opens and closes by fading in 150 ms, the bar comes down 16 px. OBS adds a box of its own.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import "../../../styles/windows"

FocusScope {
    id: root

    required property var services
    required property ShellScreen screen
    readonly property var capture: root.services.capture
    readonly property var obs: root.capture.obs
    readonly property var system: root.services.system
    readonly property var audio: root.services.audio

    // Which boxes are open; the same the next time
    property var shown: ({ capture: true, audio: true, performance: true, obs: true, settings: false })

    signal dismissed
    signal closed

    function tr(text: string): string {
        return root.services.i18n.tr(text);
    }

    function flip(name: string): void {
        root.shown = Object.assign({}, root.shown, { [name]: !root.shown[name] });
    }

    function close(): void {
        leave.start();
    }

    // The panel is away before the picture or the video begins
    function after(action: var): void {
        root.dismissed();
        later.action = action;
        later.start();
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
    Keys.onEscapePressed: root.dismissed()

    ParallelAnimation {
        id: arrive

        NumberAnimation {
            target: root
            property: "opacity"
            from: 0
            to: 1
            duration: 150
        }
        NumberAnimation {
            target: bar
            property: "anchors.topMargin"
            from: 8
            to: 24
            duration: 250
            easing.type: Easing.OutCubic
        }
    }

    SequentialAnimation {
        id: leave

        NumberAnimation {
            target: root
            property: "opacity"
            to: 0
            duration: 120
        }
        ScriptAction {
            script: {
                if (!later.running)
                    root.closed();
            }
        }
    }

    Timer {
        id: later

        property var action: null

        interval: 300
        onTriggered: {
            later.action();
            root.closed();
        }
    }

    Rectangle {
        anchors.fill: parent
        color: "#80000000"
    }

    MouseArea {
        anchors.fill: parent
        onClicked: root.dismissed()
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
                        lit: Boolean(root.shown[modelData.name])
                        onClicked: root.flip(modelData.name)
                    }
                }

                WToolbarSeparator {}

                WText {
                    Layout.leftMargin: 8
                    Layout.rightMargin: 8
                    text: root.services.clock?.timeText ?? ""
                    font.pixelSize: 14
                }

                WToolbarSeparator {}

                BarButton {
                    Layout.rightMargin: 8
                    icon.name: "settings"
                    tip: root.tr("Settings")
                    lit: root.shown.settings
                    onClicked: root.flip("settings")
                }
            }
        }
    }

    Box {
        id: captureBox

        name: "capture"
        icon: "camera"
        title: root.tr("Capture")
        x: 40
        y: 96
        width: 340

        RowLayout {
            width: parent.width
            spacing: 8

            Round {
                icon.name: "camera"
                tip: root.tr("Take screenshot")
                onClicked: root.after(() => root.capture.screenshot("screen"))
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
                        root.after(() => root.capture.record(false, false));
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
            model: root.capture.marks

            RowLayout {
                id: mark

                required property var modelData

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
                    text: mark.modelData.name
                    elide: Text.ElideRight
                    font.pixelSize: 14
                }
                WText {
                    text: mark.modelData.time
                    font.pixelSize: 14
                    color: Looks.colors.subfg
                }
                WBorderedButton {
                    text: root.tr("Stop")
                    onClicked: mark.modelData.stop()
                }
            }
        }

        SwitchLine {
            width: parent.width
            text: root.tr("Keep the last 30 seconds")
            enabled: root.capture.useObs || root.capture.canReplay
            on: root.capture.replaying
            onMoved: root.capture.toggleReplay()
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
                root.dismissed();
                root.capture.openFolder();
            }
        }
    }

    Box {
        name: "audio"
        icon: "speaker"
        title: root.tr("Audio")
        x: 40
        y: captureBox.visible ? captureBox.y + captureBox.height + 16 : 96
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

    Box {
        id: performanceBox

        name: "performance"
        icon: "desktop"
        title: root.tr("Performance")
        x: root.width - width - 40
        y: 96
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

    Box {
        name: "obs"
        icon: "video"
        title: "OBS"
        visible: root.capture.hasObs && root.shown.obs
        x: root.width - width - 40
        y: performanceBox.visible ? performanceBox.y + performanceBox.height + 16 : 96
        width: 300

        SwitchLine {
            width: parent.width
            text: root.tr("Record with OBS")
            on: root.capture.wantsObs
            onMoved: root.capture.set("wantsObs", !root.capture.wantsObs)
        }

        WText {
            width: parent.width
            visible: text !== ""
            wrapMode: Text.WordWrap
            color: Looks.colors.subfg
            text: root.obs.problem !== "" ? root.tr(root.obs.problem)
                : root.obs.state === "starting" ? root.tr("OBS is starting")
                : root.obs.failed !== "" ? root.tr("OBS could not do that. Its own window says why")
                : ""
        }

        WBorderedButton {
            width: parent.width
            visible: !root.obs.connected
            text: root.tr("Open OBS")
            onClicked: {
                root.dismissed();
                root.obs.open();
            }
        }

        SwitchLine {
            width: parent.width
            visible: root.obs.connected
            text: root.tr("Stream")
            on: root.obs.streaming
            onMoved: root.obs.order("stream", "")
        }
        SwitchLine {
            width: parent.width
            visible: root.obs.connected
            text: root.tr("Virtual camera")
            on: root.obs.camera
            onMoved: root.obs.order("camera", "")
        }

        Column {
            width: parent.width
            visible: root.obs.scenes.length > 0
            spacing: 2

            WText {
                text: root.tr("Scenes")
                color: Looks.colors.subfg
                bottomPadding: 4
            }
            Repeater {
                model: root.obs.scenes.slice(0, 8)

                WButton {
                    id: scene

                    required property string modelData

                    width: parent.width
                    implicitHeight: 32
                    text: scene.modelData
                    font.pixelSize: 14
                    colBackground: scene.modelData === root.obs.scene ? Looks.colors.bg2Hover : "transparent"
                    onClicked: root.obs.order("scene", scene.modelData)

                    Rectangle {
                        visible: scene.modelData === root.obs.scene
                        y: 8
                        width: 3
                        height: 16
                        radius: 1.5
                        color: Looks.colors.accent
                    }
                }
            }
        }

        WBorderedButton {
            width: parent.width
            visible: root.obs.connected && !root.obs.profiles.includes("Muda")
            text: root.tr("Add a recording profile to OBS")
            onClicked: root.obs.order("setup", "")
        }
        WText {
            width: parent.width
            visible: root.obs.connected && (!root.obs.profiles.includes("Muda") || root.obs.setupResult === "made")
            wrapMode: Text.WordWrap
            color: Looks.colors.subfg
            text: root.obs.setupResult === "made" ? root.tr("Profile Muda added. OBS asks once which screen it may show") : root.tr("Screen, graphics card encoder and separate sound tracks, beside your own profiles")
        }
    }

    Box {
        name: "settings"
        icon: "settings"
        title: root.tr("Settings")
        x: (root.width - width) / 2
        y: 96
        width: 380

        SwitchLine {
            width: parent.width
            text: root.tr("Count down before recording")
            on: root.capture.countdown
            onMoved: root.capture.set("countdown", !root.capture.countdown)
        }
        SwitchLine {
            width: parent.width
            text: root.tr("Record system sound")
            on: root.capture.sound
            onMoved: root.capture.set("sound", !root.capture.sound)
        }
        SwitchLine {
            width: parent.width
            text: root.tr("Keep notifications out of recordings")
            sub: root.tr("Their place is black in the video and in shared screens")
            on: root.capture.hideNotifications
            onMoved: root.capture.set("hideNotifications", !root.capture.hideNotifications)
        }
        WBorderedButton {
            id: themeButton

            property string said: ""

            width: parent.width
            visible: root.capture.hasObs
            text: themeButton.said || root.tr("Use the colors of this style in OBS")
            onClicked: root.obs.chooseTheme()

            Connections {
                target: root.obs

                function onThemeChosen(ok: bool, error: string): void {
                    themeButton.said = ok ? root.tr("Done. OBS shows it at its next start")
                        : error === "running" ? root.tr("Close OBS first, then again")
                        : error === "first" ? root.tr("Start OBS once first") : root.tr("That did not work");
                }
            }
        }
    }

    component BarButton: WToolbarButton {
        id: button

        property string tip: ""
        property bool lit: false

        implicitWidth: 40
        implicitHeight: 36
        colBackground: button.lit ? Looks.colors.bg2Hover : "transparent"

        contentItem: Item {
            FluentIcon {
                anchors.centerIn: parent
                icon: button.icon.name
                genuine: true
                implicitSize: 18
                color: button.fgColor
            }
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

        WToolTip {
            extraVisibleCondition: button.hovered
            text: button.tip
        }
    }

    component Round: WButton {
        id: round

        property string tip: ""
        property bool lit: false
        property color tint: round.lit ? Looks.colors.accentFg : round.fgColor

        Layout.fillWidth: true
        implicitHeight: 48
        opacity: round.enabled ? 1 : 0.4
        colBackground: round.lit ? Looks.colors.accent : Looks.colors.bg2Base
        colBackgroundHover: round.lit ? Looks.colors.accentHover : Looks.colors.bg2Hover
        border.width: 1
        border.color: Looks.colors.bg2Border

        contentItem: Item {
            FluentIcon {
                anchors.centerIn: parent
                icon: round.icon.name
                genuine: true
                implicitSize: 20
                color: round.tint
            }
        }

        WToolTip {
            extraVisibleCondition: round.hovered
            text: round.tip
        }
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

    component SwitchLine: RowLayout {
        id: line

        property string text: ""
        property string sub: ""
        property bool on: false

        signal moved

        spacing: 12
        opacity: line.enabled ? 1 : 0.5

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 0

            WText {
                Layout.fillWidth: true
                text: line.text
                wrapMode: Text.WordWrap
                font.pixelSize: 14
            }
            WText {
                Layout.fillWidth: true
                visible: line.sub !== ""
                text: line.sub
                wrapMode: Text.WordWrap
                color: Looks.colors.subfg
            }
        }

        WSwitch {
            id: knob

            checked: line.on
            // It shows what is, not what was asked
            onClicked: {
                line.moved();
                knob.checked = Qt.binding(() => line.on);
            }
        }
    }

    component VolumeLine: RowLayout {
        id: volume

        property string text: ""
        property string icon: ""
        property real value: 0

        signal muted
        signal changed(v: real)

        spacing: 8

        WToolbarButton {
            id: speaker

            implicitWidth: 32
            implicitHeight: 32
            Layout.alignment: Qt.AlignBottom
            onClicked: volume.muted()

            contentItem: Item {
                FluentIcon {
                    anchors.centerIn: parent
                    icon: volume.icon
                    genuine: true
                    implicitSize: 16
                    color: speaker.fgColor
                }
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 2

            WText {
                Layout.fillWidth: true
                text: volume.text
                elide: Text.ElideRight
            }
            WSlider {
                id: slider

                Layout.fillWidth: true
                value: volume.value
                onMoved: {
                    volume.changed(slider.value);
                    slider.value = Qt.binding(() => volume.value);
                }
            }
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

    component Box: Item {
        id: box

        required property string name
        required property string icon
        required property string title
        default property alias rows: body.data

        visible: Boolean(root.shown[box.name])
        height: body.implicitHeight + 40 + 16

        WRectangularShadow {
            target: face
        }

        Rectangle {
            id: face

            anchors.fill: parent
            radius: Looks.radius.large
            color: Looks.colors.bg0Base
            border.width: 1
            border.color: Looks.colors.bg2Border
        }

        MouseArea {
            anchors.fill: parent
        }

        MouseArea {
            width: parent.width
            height: 32
            drag.target: box
            drag.minimumX: 0
            drag.maximumX: root.width - box.width
            drag.minimumY: 0
            drag.maximumY: root.height - 40
        }

        FluentIcon {
            x: 12
            y: 10
            icon: box.icon
            genuine: true
            implicitSize: 14
        }

        WText {
            x: 34
            height: 34
            text: box.title
        }

        WToolbarButton {
            id: shut

            anchors.right: parent.right
            anchors.margins: 4
            y: 4
            implicitWidth: 28
            implicitHeight: 28
            onClicked: root.flip(box.name)

            contentItem: Item {
                FluentIcon {
                    anchors.centerIn: parent
                    icon: "dismiss"
                    implicitSize: 14
                    color: shut.fgColor
                }
            }
        }

        Column {
            id: body

            x: 16
            y: 40
            width: box.width - 32
            spacing: 14
        }
    }
}
