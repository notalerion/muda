// SPDX-License-Identifier: GPL-3.0-or-later
// From: prototype/profiles/slots/recorder/nothing/RecorderCard.qml and shell/modules/utilities/cards/Record.qml
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.Scheme
import qs.components
import qs.components.controls
import qs.pieces

StyledRect {
    id: root

    required property var panel
    readonly property var services: root.panel.services
    readonly property var capture: root.services.capture
    readonly property var obs: root.capture.obs

    implicitWidth: 500
    implicitHeight: rows.implicitHeight + Tokens.padding.extraLarge * 2
    radius: Tokens.rounding.extraLarge
    color: Colours.palette.surfaceContainer
    focus: true
    Component.onCompleted: root.forceActiveFocus()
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

        anchors.fill: parent
        anchors.margins: Tokens.padding.extraLarge
        spacing: Tokens.spacing.medium

        RowLayout {
            Layout.fillWidth: true

            StyledText {
                Layout.fillWidth: true
                text: root.tr("Recorder")
                font: Tokens.font.title.medium
                elide: Text.ElideRight
            }
            StyledText {
                text: root.capture.recording ? root.capture.recordTime : root.capture.useObs ? "OBS" : ""
                color: root.capture.recording ? Colours.palette.error : Colours.palette.onSurfaceVariant
                font: Tokens.font.body.medium
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: Tokens.spacing.small

            Tile {
                text: root.tr(root.capture.recording ? "Stop" : "Screen")
                icon: root.capture.recording ? "stop" : "screen_record"
                lit: true
                disabled: root.capture.recorder === ""
                onClicked: {
                    if (root.capture.recording)
                        root.capture.stopRecording();
                    else
                        root.record(false);
                }
            }
            Tile {
                visible: !root.capture.recording && !root.capture.useObs
                text: root.tr("Area")
                icon: "screenshot_region"
                disabled: root.capture.recorder === ""
                onClicked: root.record(true)
            }
            Tile {
                visible: root.capture.recording && root.capture.canPause
                text: root.tr(root.capture.paused ? "Resume" : "Pause")
                icon: root.capture.paused ? "play_arrow" : "pause"
                onClicked: root.capture.togglePause()
            }
            Tile {
                text: root.tr("Microphone")
                icon: root.capture.mic ? "mic" : "mic_off"
                lit: root.capture.mic
                onClicked: root.capture.set("mic", !root.capture.mic)
            }
            Tile {
                text: root.tr("Sound")
                icon: root.capture.sound ? "volume_up" : "volume_off"
                lit: root.capture.sound
                onClicked: root.capture.set("sound", !root.capture.sound)
            }
        }

        Repeater {
            model: root.capture.marks.length

            RowLayout {
                id: mark

                required property int index
                readonly property var now: root.capture.marks[mark.index] ?? null

                Layout.fillWidth: true
                spacing: Tokens.spacing.medium

                MaterialIcon {
                    text: "screen_record"
                    color: Colours.palette.error
                }
                StyledText {
                    Layout.fillWidth: true
                    text: mark.now?.name ?? ""
                    elide: Text.ElideRight
                }
                Word {
                    text: root.tr("Stop")
                    onClicked: mark.now?.stop()
                }
            }
        }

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
        Choice {
            what: choices.all.wantsObs
        }
        StyledText {
            Layout.fillWidth: true
            visible: text !== ""
            wrapMode: Text.WordWrap
            color: Colours.palette.onSurfaceVariant
            font: Tokens.font.body.small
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
            spacing: Tokens.spacing.extraSmall

            Repeater {
                model: root.obs.scenes.slice(0, 8)

                TextButton {
                    id: scene

                    required property string modelData

                    stateLayer.tab: true
                    type: scene.modelData === root.obs.scene ? TextButton.Filled : TextButton.Tonal
                    text: scene.modelData
                    label.width: Math.min(scene.label.implicitWidth, 200)
                    label.elide: Text.ElideRight
                    implicitWidth: scene.label.width + scene.horizontalPadding * 2
                    onClicked: root.obs.order("scene", scene.modelData)
                }
            }
        }

        Flow {
            Layout.fillWidth: true
            spacing: Tokens.spacing.extraSmall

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

    component Tile: ColumnLayout {
        id: tile

        required property string text
        required property string icon
        property bool lit: false
        property alias disabled: key.disabled

        signal clicked

        Layout.fillWidth: true
        Layout.preferredWidth: 1
        spacing: Tokens.spacing.extraSmall

        IconButton {
            id: key

            Layout.fillWidth: true
            stateLayer.tab: true
            icon: tile.icon
            description: tile.text
            type: tile.lit ? IconButton.Filled : IconButton.Tonal
            font: Tokens.font.icon.large
            padding: Tokens.padding.medium
            onClicked: tile.clicked()
        }
        StyledText {
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            text: tile.text
            color: Colours.palette.onSurfaceVariant
            font: Tokens.font.label.medium
            elide: Text.ElideRight
        }
    }

    component Word: TextButton {
        stateLayer.tab: true
        type: TextButton.Text
        inactiveColour: "transparent"
    }

    component Choice: RowLayout {
        id: choice

        required property var what

        Layout.fillWidth: true
        visible: choice.what.there
        spacing: Tokens.spacing.medium

        StyledText {
            Layout.fillWidth: true
            text: choice.what.text
            color: choice.what.can ? Colours.palette.onSurface : Colours.palette.outline
            elide: Text.ElideRight
        }
        StyledSwitch {
            checked: choice.what.on
            disabled: !choice.what.can
            onToggled: choice.what.press()
        }
    }
}
