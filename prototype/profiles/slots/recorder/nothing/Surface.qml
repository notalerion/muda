// SPDX-License-Identifier: GPL-3.0-or-later
// Recording in the nothing style: one card (Windows+G) with record, the last 30 seconds, microphone,
// sound and OBS; 3, 2, 1 in dots; and a pill beside the area while it records. The default style and
// styles without this part use it too, in their colours (shell/profiles/CaptureHost.qml).
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import "../../../styles/nothing"

Scope {
    id: root

    required property ShellScreen screen
    required property var tokens
    required property var services
    required property var bus
    property bool committed: false

    readonly property bool surfaceReady: true
    readonly property bool mustMap: false
    readonly property string surfaceNamespace: "muda-proto-recorder-nothing"
    readonly property int reportedExclusiveZone: 0
    readonly property string screenName: root.screen ? root.screen.name : ""
    readonly property var capture: root.services.capture
    readonly property var obs: root.capture.obs
    readonly property bool mine: root.screenName === root.capture.recordScreen
    readonly property bool counts: root.capture.counting > 0 && root.mine
    // The pill of a whole screen goes to another one: it must not be in the video
    readonly property bool records: root.capture.recording && (root.capture.area ? root.mine : !root.mine && root.capture.recordScreen !== "" && root.screenName === root.services.wm?.focusedMonitor)
    readonly property bool overlayActive: root.committed && (root.counts || root.records)
    readonly property bool visible: Boolean((panelLoader.item as PanelWindow)?.visible || (overlayLoader.item as PanelWindow)?.visible)
    readonly property bool backingWindowVisible: Boolean((panelLoader.item as PanelWindow)?.backingWindowVisible)

    property bool open: false

    function dismiss(): void {
        root.bus.close("recorder", root.screenName);
    }

    function record(region: bool): void {
        root.capture.recordSoon(region);
        root.dismiss();
    }

    function tr(text: string): string {
        return root.services.i18n.tr(text);
    }

    onCommittedChanged: {
        if (!root.committed)
            root.open = false;
    }

    GlyphTheme {
        id: theme

        tokens: root.tokens
        services: root.services
    }

    Connections {
        target: root.bus

        function onSlotOpenChanged(slot: string, screenName: string, isOpen: bool): void {
            if (slot !== "recorder" || (screenName !== "" && screenName !== root.screenName))
                return;
            if (isOpen && root.services.session?.locked)
                root.dismiss();
            else
                root.open = isOpen;
        }
    }

    Connections {
        target: root.services.session ?? null

        function onLockedChanged(): void {
            if (root.services.session.locked && root.open)
                root.dismiss();
        }
    }

    Loader {
        id: panelLoader

        active: root.committed && root.open

        // qmllint disable uncreatable-type
        sourceComponent: PanelWindow {
            // qmllint enable uncreatable-type
            id: panel

            screen: root.screen
            visible: root.committed && root.open
            color: "transparent"

            WlrLayershell.namespace: "muda-proto-recorder-nothing"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.exclusionMode: ExclusionMode.Ignore
            WlrLayershell.keyboardFocus: panel.visible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }

            MouseArea {
                anchors.fill: parent
                onClicked: root.dismiss()
            }

            Loader {
                anchors.centerIn: parent
                active: panel.visible
                focus: true
                sourceComponent: card
            }
        }
    }

    Component {
        id: card

        Rectangle {
            id: face

            width: 420
            height: rows.implicitHeight + 48
            radius: 28
            color: theme.s1
            border.width: 1
            border.color: theme.s3
            focus: true
            Component.onCompleted: {
                face.forceActiveFocus();
                root.capture.setGpuActive(true);
                root.services.system.setStatsActive(true);
            }
            Component.onDestruction: {
                root.capture.setGpuActive(false);
                root.services.system.setStatsActive(false);
            }
            Keys.onEscapePressed: root.dismiss()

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
                        color: theme.fg
                        px: 13
                    }
                    GlyphLabel {
                        text: root.capture.recording ? root.capture.recordTime : root.capture.useObs ? "OBS" : ""
                        color: root.capture.recording ? theme.danger : theme.grey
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
                            color: theme.danger
                        }
                    }
                    Tile {
                        visible: !root.capture.recording && !root.capture.useObs
                        text: root.tr("Area")
                        enabled: root.capture.recorder !== ""
                        onClicked: root.record(true)

                        DotIcon {
                            anchors.horizontalCenter: parent.horizontalCenter
                            y: 16
                            name: "expand_content"
                            size: 22
                            color: theme.fg
                        }
                    }
                    Tile {
                        visible: root.capture.recording && root.capture.canPause
                        text: root.capture.paused ? root.tr("Resume") : root.tr("Pause")
                        onClicked: root.capture.togglePause()

                        PauseMark {
                            anchors.horizontalCenter: parent.horizontalCenter
                            y: 18
                        }
                    }
                    Tile {
                        text: root.tr("Microphone")
                        lit: root.capture.mic
                        onClicked: root.capture.set("mic", !root.capture.mic)

                        DotIcon {
                            anchors.horizontalCenter: parent.horizontalCenter
                            y: 16
                            name: root.capture.mic ? "mic" : "mic_off"
                            size: 22
                            color: root.capture.mic ? theme.ink : theme.fg
                        }
                    }
                    Tile {
                        text: root.tr("Sound")
                        lit: root.capture.sound
                        onClicked: root.capture.set("sound", !root.capture.sound)

                        DotIcon {
                            anchors.horizontalCenter: parent.horizontalCenter
                            y: 16
                            name: root.capture.sound ? "volume_up" : "volume_off"
                            size: 22
                            color: root.capture.sound ? theme.ink : theme.fg
                        }
                    }
                }

                // What records the screen now, each with its own stop
                Repeater {
                    model: root.capture.marks

                    RowLayout {
                        id: mark

                        required property var modelData

                        Layout.fillWidth: true
                        spacing: 10

                        Rectangle {
                            implicitWidth: 8
                            implicitHeight: 8
                            radius: 4
                            color: theme.danger
                        }
                        GlyphLabel {
                            Layout.fillWidth: true
                            text: mark.modelData.name
                            elide: Text.ElideRight
                            color: theme.fg
                        }
                        Word {
                            text: root.tr("Stop")
                            onClicked: mark.modelData.stop()
                        }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    // Caelestia itself has them in its dashboard
                    visible: root.services.system.memPercent > 0
                    spacing: 16

                    Repeater {
                        model: [["CPU", root.services.system.cpuPercent], ...(root.capture.hasGpu ? [["GPU", root.capture.gpuPercent]] : []), ["RAM", root.services.system.memPercent]]

                        ColumnLayout {
                            id: meter

                            required property var modelData

                            Layout.fillWidth: true
                            spacing: 6

                            GlyphLabel {
                                text: `${meter.modelData[0]} ${Math.round(meter.modelData[1] * 100)}`
                                color: theme.grey
                                px: 11
                            }
                            GlyphSegments {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 6
                                count: 12
                                value: meter.modelData[1]
                                onColor: theme.fg
                                offColor: theme.s3
                            }
                        }
                    }
                }

                Rule {}

                Choice {
                    text: root.tr("Keep the last 30 seconds")
                    enabled: root.capture.useObs || root.capture.canReplay
                    on: root.capture.replaying
                    onMoved: root.capture.toggleReplay()
                }
                Word {
                    visible: root.capture.replaying
                    text: root.tr("Save the last 30 seconds")
                    onClicked: root.capture.saveReplay()
                }
                Choice {
                    text: root.tr("Count down before recording")
                    on: root.capture.countdown
                    onMoved: root.capture.set("countdown", !root.capture.countdown)
                }
                Choice {
                    text: root.tr("Keep notifications out of recordings")
                    on: root.capture.hideNotifications
                    onMoved: root.capture.set("hideNotifications", !root.capture.hideNotifications)
                }

                Rule {
                    visible: root.capture.hasObs
                }

                Choice {
                    visible: root.capture.hasObs
                    text: root.tr("Record with OBS")
                    on: root.capture.wantsObs
                    onMoved: root.capture.set("wantsObs", !root.capture.wantsObs)
                }
                GlyphLabel {
                    Layout.fillWidth: true
                    visible: root.capture.hasObs && text !== ""
                    wrapMode: Text.WordWrap
                    color: theme.grey
                    px: 11
                    text: root.obs.problem !== "" ? root.tr(root.obs.problem) : root.obs.state === "starting" ? root.tr("OBS is starting") : root.obs.failed !== "" ? root.tr("OBS could not do that. Its own window says why") : ""
                }
                Choice {
                    visible: root.obs.connected
                    text: root.tr("Stream")
                    on: root.obs.streaming
                    onMoved: root.obs.order("stream", "")
                }
                Choice {
                    visible: root.obs.connected
                    text: root.tr("Virtual camera")
                    on: root.obs.camera
                    onMoved: root.obs.order("camera", "")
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
                            color: scene.now ? theme.fg : theme.s3

                            GlyphLabel {
                                id: sceneName

                                anchors.centerIn: parent
                                width: Math.min(implicitWidth, 200)
                                elide: Text.ElideRight
                                text: scene.modelData
                                px: 11
                                color: scene.now ? theme.ink : theme.fg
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
                            root.dismiss();
                            root.capture.openFolder();
                        }
                    }
                    Word {
                        visible: root.capture.hasObs && !root.obs.connected
                        text: root.tr("Open OBS")
                        onClicked: {
                            root.dismiss();
                            root.obs.open();
                        }
                    }
                    Word {
                        visible: root.obs.connected && !root.obs.profiles.includes("Muda")
                        text: root.tr("Add a recording profile")
                        onClicked: root.obs.order("setup", "")
                    }
                    Word {
                        id: themeWord

                        property string said: ""

                        visible: root.capture.hasObs
                        text: themeWord.said || root.tr("Style colors in OBS")
                        onClicked: root.obs.chooseTheme()

                        Connections {
                            target: root.obs

                            function onThemeChosen(ok: bool, error: string): void {
                                themeWord.said = ok ? root.tr("Done. OBS shows it at its next start") : error === "running" ? root.tr("Close OBS first, then again") : error === "first" ? root.tr("Start OBS once first") : root.tr("That did not work");
                            }
                        }
                    }
                }
            }
        }
    }

    Loader {
        id: overlayLoader

        active: root.overlayActive

        // qmllint disable uncreatable-type
        sourceComponent: PanelWindow {
            // qmllint enable uncreatable-type
            id: overlay

            readonly property rect area: root.capture.area ? Qt.rect(root.capture.area.x - root.screen.x, root.capture.area.y - root.screen.y, root.capture.area.width, root.capture.area.height) : Qt.rect(0, 0, overlay.width, overlay.height)

            screen: root.screen
            visible: root.overlayActive
            color: "transparent"

            WlrLayershell.namespace: "muda-proto-recorder-strip-nothing"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.exclusionMode: ExclusionMode.Ignore
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }

            mask: Region {
                item: pill
            }

            Rectangle {
                visible: Boolean(root.capture.area)
                x: overlay.area.x - 2
                y: overlay.area.y - 2
                width: overlay.area.width + 4
                height: overlay.area.height + 4
                color: "transparent"
                border.width: 2
                border.color: root.counts ? theme.fg : theme.danger
            }

            Rectangle {
                visible: root.counts
                x: overlay.area.x + (overlay.area.width - width) / 2
                y: overlay.area.y + (overlay.area.height - height) / 2
                width: 140
                height: 140
                radius: 70
                color: theme.bg

                GlyphNum {
                    anchors.centerIn: parent
                    text: String(root.capture.counting)
                    px: 90
                    color: theme.fg
                }
            }

            Rectangle {
                id: pill

                readonly property bool above: overlay.area.y >= 60
                readonly property bool below: overlay.height - overlay.area.y - overlay.area.height >= 60

                visible: !root.capture.area || pill.above || pill.below
                x: Math.round(Math.max(8, Math.min(overlay.width - width - 8, overlay.area.x + (overlay.area.width - width) / 2)))
                y: Math.round(!root.capture.area ? 48 : pill.above ? overlay.area.y - height - 12 : overlay.area.y + overlay.area.height + 12)
                width: pillRow.implicitWidth + 32
                height: 44
                radius: 22
                color: theme.bg
                border.width: 1
                border.color: theme.s3

                RowLayout {
                    id: pillRow

                    anchors.centerIn: parent
                    spacing: 16

                    Rectangle {
                        implicitWidth: 12
                        implicitHeight: 12
                        radius: stopArea.containsMouse ? 2 : 6
                        color: theme.danger

                        MouseArea {
                            id: stopArea

                            anchors.fill: parent
                            anchors.margins: -12
                            hoverEnabled: true
                            onClicked: root.capture.stopRecording()
                        }
                    }
                    GlyphLabel {
                        text: root.counts ? root.tr("Cancel") : root.capture.recordTime
                        color: root.capture.paused ? theme.grey : theme.fg
                        px: 13

                        MouseArea {
                            anchors.fill: parent
                            enabled: root.counts
                            onClicked: root.capture.cancelCountdown()
                        }
                    }
                    PauseMark {
                        visible: !root.counts && root.capture.canPause

                        MouseArea {
                            anchors.fill: parent
                            anchors.margins: -10
                            onClicked: root.capture.togglePause()
                        }
                    }
                    DotIcon {
                        visible: !root.counts && !root.capture.useObs
                        name: root.capture.mic ? "mic" : "mic_off"
                        size: 18
                        color: root.capture.mic ? theme.fg : theme.grey

                        MouseArea {
                            anchors.fill: parent
                            anchors.margins: -8
                            onClicked: root.capture.set("mic", !root.capture.mic)
                        }
                    }
                    DotIcon {
                        visible: !root.counts && !root.capture.useObs
                        name: "delete"
                        size: 18
                        color: theme.grey

                        MouseArea {
                            anchors.fill: parent
                            anchors.margins: -8
                            onClicked: root.capture.discardRecording()
                        }
                    }
                }
            }
        }
    }

    // Two bars, or a dot to go on
    component PauseMark: Item {
        implicitWidth: 16
        implicitHeight: 16

        Repeater {
            model: root.capture.paused ? 1 : 2

            Rectangle {
                required property int index

                x: root.capture.paused ? 2 : 2 + index * 8
                y: root.capture.paused ? 2 : 1
                width: root.capture.paused ? 12 : 4
                height: root.capture.paused ? 12 : 14
                radius: width / 2
                color: theme.fg
            }
        }
    }

    component Rule: Rectangle {
        Layout.fillWidth: true
        implicitHeight: 1
        color: theme.s3
    }

    component Tile: Rectangle {
        id: tile

        property string text: ""
        property bool lit: false

        signal clicked

        Layout.fillWidth: true
        implicitHeight: 76
        radius: 20
        opacity: tile.enabled ? 1 : 0.4
        color: tile.lit ? theme.fg : tileArea.containsMouse ? theme.s3 : theme.s2

        GlyphLabel {
            anchors.horizontalCenter: parent.horizontalCenter
            y: 50
            text: tile.text
            px: 9
            color: tile.lit ? theme.ink : theme.grey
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

        color: wordArea.containsMouse ? theme.fg : theme.grey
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

        property string text: ""
        property bool on: false

        signal moved

        Layout.fillWidth: true
        opacity: choice.enabled ? 1 : 0.4

        GlyphLabel {
            Layout.fillWidth: true
            text: choice.text
            elide: Text.ElideRight
            color: theme.fg
            px: 11
        }
        Rectangle {
            implicitWidth: 40
            implicitHeight: 22
            radius: 11
            color: choice.on ? theme.fg : theme.s3

            Rectangle {
                x: choice.on ? 21 : 3
                y: 3
                width: 16
                height: 16
                radius: 8
                color: choice.on ? theme.accent : theme.grey

                Behavior on x {
                    NumberAnimation {
                        duration: 120
                    }
                }
            }
            MouseArea {
                anchors.fill: parent
                onClicked: choice.moved()
            }
        }
    }
}
