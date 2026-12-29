// Adapted from end-4/dots-hyprland (waffle/actionCenter/volumeControl/VolumeControl.qml), GPL-3.0-only.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import "../../../styles/windows"

Item {
    id: root

    required property var services
    required property var bus
    property string screenName: ""
    property bool output: true

    readonly property var eq: root.services?.equaliser ?? null

    signal backRequested()

    Component.onCompleted: root.eq?.hold(true)
    Component.onDestruction: root.eq?.hold(false)

    function tr(text: string): string {
        return root.services?.i18n ? root.services.i18n.tr(text) : text;
    }

    WPanelPageColumn {
        anchors.fill: parent

        BodyRectangle {
            implicitHeight: 400
            implicitWidth: 358

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 4
                spacing: 4

                HeaderRow {
                    Layout.fillWidth: true
                    title: root.output ? root.tr("Sound output") : root.tr("Sound input")
                    onBackRequested: root.backRequested()
                }

                StyledFlickable {
                    id: flickable

                    Layout.fillHeight: true
                    Layout.fillWidth: true
                    contentHeight: contentLayout.implicitHeight
                    contentWidth: width
                    clip: true

                    ColumnLayout {
                        id: contentLayout

                        width: flickable.width
                        spacing: 4

                        SectionText {
                            text: root.output ? root.tr("Output device") : root.tr("Input device")
                        }

                        Repeater {
                            model: ScriptModel {
                                values: root.output ? (root.services?.audio?.sinks ?? []) : (root.services?.audio?.sources ?? [])
                                objectProp: "id"
                            }

                            delegate: WChoiceButton {
                                id: deviceChoice

                                required property var modelData

                                Layout.fillWidth: true
                                icon.name: WIcons.audioDeviceIcon(deviceChoice.modelData)
                                text: String(deviceChoice.modelData?.name ?? deviceChoice.modelData?.id ?? "")
                                checked: Boolean(deviceChoice.modelData?.isDefault ?? false)

                                onClicked: {
                                    const devId = deviceChoice.modelData?.id;
                                    if (devId === undefined || devId === null)
                                        return;
                                    if (root.output && root.services?.audio?.setSink)
                                        root.services.audio.setSink(devId);
                                    else if (!root.output && root.services?.audio?.setSource)
                                        root.services.audio.setSource(devId);
                                }
                            }
                        }

                        WPanelSeparator {
                            color: Looks.colors.bg2Hover
                        }

                        SectionText {
                            text: root.tr("Volume mixer")
                        }

                        VolumeEntry {
                            Layout.fillWidth: true
                            label: root.output ? root.tr("Master output") : root.tr("Microphone")
                            iconName: root.output ? WIcons.volumeIcon : WIcons.micIcon
                            monochrome: true
                            volume: root.output ? Number(root.services?.audio?.volume ?? 0) : Number(root.services?.audio?.micVolume ?? 1)
                            muted: root.output ? Boolean(root.services?.audio?.muted ?? false) : Boolean(root.services?.audio?.micMuted ?? false)

                            onMuteToggled: {
                                if (root.output && root.services?.audio?.toggleMute)
                                    root.services.audio.toggleMute();
                                else if (!root.output && root.services?.audio?.toggleMicMute)
                                    root.services.audio.toggleMicMute();
                            }

                            onVolumeMoved: value => {
                                if (root.output && root.services?.audio?.setVolume)
                                    root.services.audio.setVolume(value);
                                else if (!root.output && root.services?.audio?.setMicVolume)
                                    root.services.audio.setMicVolume(value);
                            }
                        }

                        Repeater {
                            model: ScriptModel {
                                values: root.output ? (root.services?.audio?.streams ?? []) : []
                                objectProp: "id"
                            }

                            delegate: VolumeEntry {
                                id: streamEntry

                                required property var modelData

                                Layout.fillWidth: true
                                label: String(streamEntry.modelData?.name ?? "")
                                iconName: WIcons.audioAppIcon(streamEntry.modelData)
                                monochrome: false
                                volume: Number(streamEntry.modelData?.volume ?? 0)
                                muted: Boolean(streamEntry.modelData?.muted ?? false)

                                onMuteToggled: {
                                    const sid = streamEntry.modelData?.id;
                                    if (sid !== undefined && sid !== null && root.services?.audio?.toggleStreamMute)
                                        root.services.audio.toggleStreamMute(sid);
                                }

                                onVolumeMoved: value => {
                                    const sid = streamEntry.modelData?.id;
                                    if (sid !== undefined && sid !== null && root.services?.audio?.setStreamVolume)
                                        root.services.audio.setStreamVolume(sid, value);
                                }
                            }
                        }

                        WPanelSeparator {
                            visible: root.output && Boolean(root.eq?.available)
                            color: Looks.colors.bg2Hover
                        }

                        // The equaliser of the output in use
                        RowLayout {
                            Layout.fillWidth: true
                            Layout.rightMargin: 12
                            visible: root.output && Boolean(root.eq?.available)

                            SectionText {
                                Layout.fillWidth: true
                                text: root.tr("Equaliser")
                            }

                            WSwitch {
                                checked: Boolean(root.eq?.on)
                                Accessible.name: root.tr("Equaliser")
                                onToggled: root.eq.setOn(root.eq.current, checked)
                            }
                        }

                        Loader {
                            Layout.fillWidth: true
                            Layout.leftMargin: 12
                            Layout.rightMargin: 12
                            Layout.preferredHeight: 48
                            active: root.output && Boolean(root.eq?.available)
                            visible: active
                            sourceComponent: root.eq?.graph ?? null
                            onLoaded: {
                                const g = item as Item;
                                g.still = true;
                                g.gains = Qt.binding(() => root.eq?.gains(root.eq.current) ?? []);
                                g.lit = Qt.binding(() => Boolean(root.eq?.on));
                                g.accent = Qt.binding(() => Looks.colors.accent);
                                g.grid = Qt.binding(() => Looks.colors.bg2Hover);
                            }
                        }

                        Repeater {
                            model: root.output && root.eq?.available ? root.eq.presets : []

                            delegate: WChoiceButton {
                                required property var modelData

                                Layout.fillWidth: true
                                text: modelData.name
                                checked: Boolean(root.eq?.on) && root.eq.preset(root.eq.current) === modelData.id
                                onClicked: root.eq.pick(root.eq.current, modelData.id)
                            }
                        }
                    }
                }
            }
        }

        WPanelSeparator {}

        FooterRectangle {
            WTextButton {
                anchors {
                    verticalCenter: parent.verticalCenter
                    left: parent.left
                }
                text: root.tr("More volume settings")
                onClicked: {
                    if (root.bus)
                        root.bus.close("quickSettings", root.screenName);
                    if (typeof root.services?.session?.openSettings === "function")
                        root.services.session.openSettings("audio");
                    else if (root.services?.session?.execApp)
                        root.services.session.execApp("audio");
                }
            }
        }
    }
}
