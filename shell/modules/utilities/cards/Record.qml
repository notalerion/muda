pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Components
import Caelestia.Config
import Caelestia.I18n
import Caelestia.Scheme
import qs.components
import qs.components.controls
import qs.modules.nexus

StyledRect {
    id: root

    required property var props
    required property ScreenState screenState
    readonly property var capture: SettingsKit.services?.capture ?? null
    readonly property bool recording: Boolean(root.capture?.recording) || (root.capture?.counting ?? 0) > 0
    readonly property bool paused: Boolean(root.capture?.paused)
    readonly property real nonAnimHeight: btnLayout.implicitHeight + (micLayout.visible ? micLayout.implicitHeight + layout.spacing : 0) + listOrControls.implicitHeight + layout.spacing + layout.anchors.margins * 2

    function record(region: bool, sound: bool): void {
        root.capture.set("sound", sound);
        root.screenState.utilities = false;
        root.capture.recordSoon(region);
    }

    implicitHeight: layout.implicitHeight + layout.anchors.margins * 2

    radius: Tokens.rounding.large
    color: Colours.tPalette.surfaceContainer

    ColumnLayout {
        id: layout

        anchors.fill: parent
        anchors.margins: Tokens.padding.large
        spacing: Tokens.spacing.medium

        RowLayout {
            id: btnLayout

            spacing: Tokens.spacing.medium

            StyledRect {
                implicitWidth: implicitHeight
                implicitHeight: {
                    const h = icon.implicitHeight + Tokens.padding.small * 2;
                    return h - (h % 2);
                }

                radius: Tokens.rounding.full
                color: root.recording ? Colours.palette.secondary : Colours.palette.secondaryContainer

                MaterialIcon {
                    id: icon

                    anchors.centerIn: parent
                    anchors.verticalCenterOffset: 1
                    text: "screen_record"
                    color: root.recording ? Colours.palette.onSecondary : Colours.palette.onSecondaryContainer
                    fontStyle: Tokens.font.icon.large
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0

                StyledText {
                    Layout.fillWidth: true
                    text: Tr.tr("Recorder")
                    font: Tokens.font.body.medium
                    elide: Text.ElideRight
                }

                StyledText {
                    Layout.fillWidth: true
                    text: root.paused ? Tr.trCtx("Paused", "recorder state") : root.recording ? Tr.trCtx("Running...", "recorder state") : root.capture && !root.capture.recorder ? Tr.tr("Needs wf-recorder or gpu-screen-recorder") : Tr.trCtx("Ready", "recorder state")
                    color: Colours.palette.onSurfaceVariant
                    font: Tokens.font.body.small
                    elide: Text.ElideRight
                    animate: true
                }
            }

            SplitButton {
                disabled: root.recording || !root.capture?.recorder

                active: menuItems.find(m => root.props.recordingMode === m.icon + m.text) ?? menuItems[0]
                menu.onItemSelected: item => root.props.recordingMode = item.icon + item.text

                menuItems: [
                    MenuItem {
                        icon: "fullscreen"
                        text: Tr.tr("Record fullscreen")
                        activeText: Tr.trCtx("Fullscreen", "recording mode")
                        onClicked: root.record(false, false)
                    },
                    MenuItem {
                        icon: "screenshot_region"
                        text: Tr.tr("Record region")
                        activeText: Tr.trCtx("Region", "recording mode")
                        onClicked: root.record(true, false)
                    },
                    MenuItem {
                        icon: "select_to_speak"
                        text: Tr.tr("Record fullscreen with sound")
                        activeText: Tr.trCtx("Fullscreen", "recording mode")
                        onClicked: root.record(false, true)
                    },
                    MenuItem {
                        icon: "volume_up"
                        text: Tr.tr("Record region with sound")
                        activeText: Tr.trCtx("Region", "recording mode")
                        onClicked: root.record(true, true)
                    }
                ]
            }
        }

        RowLayout {
            id: micLayout

            visible: Boolean(root.capture?.can.sound) && !root.capture.useObs
            spacing: Tokens.spacing.medium

            MaterialIcon {
                text: root.capture?.mic ? "mic" : "mic_off"
                fontStyle: Tokens.font.icon.large
            }

            StyledText {
                Layout.fillWidth: true
                text: Tr.tr("Microphone")
                font: Tokens.font.body.medium
                elide: Text.ElideRight
            }

            StyledSwitch {
                checked: Boolean(root.capture?.mic)
                onToggled: root.capture.set("mic", checked)
            }
        }

        Loader {
            id: listOrControls

            property bool running: root.recording

            asynchronous: true
            Layout.fillWidth: true
            Layout.preferredHeight: implicitHeight
            sourceComponent: running ? recordingControls : recordingList
            clip: Layout.preferredHeight < implicitHeight

            Behavior on Layout.preferredHeight {
                id: locHeightAnim

                enabled: false

                Anim {}
            }

            Behavior on running {
                SequentialAnimation {
                    Anim {
                        target: listOrControls
                        property: "opacity"
                        to: 0
                        type: Anim.DefaultEffects
                    }
                    PropertyAction {
                        target: locHeightAnim
                        property: "enabled"
                        value: true
                    }
                    PropertyAction {}
                    ParallelAnimation {
                        SequentialAnimation {
                            PauseAnimation {
                                duration: 100
                            }
                            PropertyAction {
                                target: locHeightAnim
                                property: "enabled"
                                value: false
                            }
                        }
                        Anim {
                            target: listOrControls
                            property: "opacity"
                            to: 1
                            type: Anim.SlowEffects
                        }
                    }
                }
            }
        }
    }

    Component {
        id: recordingList

        RecordingList {
            props: root.props
            screenState: root.screenState
            folder: root.capture?.folder ?? ""
        }
    }

    Component {
        id: recordingControls

        RowLayout {
            spacing: Tokens.spacing.medium

            StyledRect {
                radius: Tokens.rounding.full
                color: root.paused ? Colours.palette.tertiary : Colours.palette.error

                implicitWidth: recText.implicitWidth + Tokens.padding.medium * 2
                implicitHeight: recText.implicitHeight + Tokens.padding.large

                StyledText {
                    id: recText

                    anchors.centerIn: parent
                    animate: true
                    text: root.paused ? Tr.trCtx("PAUSED", "recording status") : Tr.trCtx("REC", "recording status")
                    color: root.paused ? Colours.palette.onTertiary : Colours.palette.onError
                    font: Tokens.font.mono.small
                }

                Behavior on implicitWidth {
                    Anim {}
                }

                SequentialAnimation on opacity {
                    running: !root.paused
                    alwaysRunToEnd: true
                    loops: Animation.Infinite

                    Anim {
                        from: 1
                        to: 0
                        duration: Tokens.anim.durations.large
                        easing: Tokens.anim.emphasizedAccel
                    }
                    Anim {
                        from: 0
                        to: 1
                        duration: Tokens.anim.durations.extraLarge
                        easing: Tokens.anim.emphasizedDecel
                    }
                }
            }

            StyledText {
                Layout.fillWidth: true
                // TRANSLATORS: %1 = elapsed recording duration, e.g. 01:23
                text: Tr.tr("Recording for %1").arg(root.capture?.recordTime ?? "")
                font: Tokens.font.body.medium
                elide: Text.ElideMiddle
            }

            ButtonRow {
                spacing: Tokens.spacing.extraSmall

                Key {
                    label.animate: true
                    visible: Boolean(root.capture?.canPause)
                    icon: root.paused ? "play_arrow" : "pause"
                    isToggle: true
                    checked: root.paused
                    type: IconButton.Tonal
                    onClicked: {
                        root.capture?.togglePause();
                        internalChecked = Qt.binding(() => root.paused);
                    }
                }

                Key {
                    icon: "stop"
                    inactiveColour: Colours.palette.error
                    inactiveOnColour: Colours.palette.onError
                    onClicked: root.capture?.stopRecording()
                }
            }
        }
    }

    component Key: IconButton {
        shapeMorph: true
        isRound: true
        font: Tokens.font.icon.medium
        implicitWidth: {
            const width = label.implicitHeight + Tokens.padding.large * 2;
            return width + width % 2;
        }
    }
}
