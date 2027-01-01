// Adapted from end-4/dots-hyprland (waffle/actionCenter/volumeControl/VolumeControl.qml), GPL-3.0-only.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import "../../../styles/windows"

ControlPage {
    id: root

    property bool output: true

    readonly property var audio: root.services?.audio ?? null
    readonly property var eq: root.services?.equaliser ?? null
    readonly property var side: root.output ? ({
            title: root.tr("Sound output"),
            devicesText: root.tr("Output device"),
            devices: root.audio?.sinks,
            master: root.tr("Master output"),
            icon: WIcons.volumeIcon,
            volume: root.audio?.volume,
            muted: root.audio?.muted,
            toggleMute: () => root.audio.toggleMute(),
            setVolume: value => root.audio.setVolume(value)
        }) : ({
            title: root.tr("Sound input"),
            devicesText: root.tr("Input device"),
            devices: root.audio?.sources,
            master: root.tr("Microphone"),
            icon: WIcons.micIcon,
            volume: root.audio?.micVolume,
            muted: root.audio?.micMuted,
            toggleMute: () => root.audio.toggleMicMute(),
            setVolume: value => root.audio.setMicVolume(value)
        })

    readonly property var together: root.services?.together ?? null

    readonly property var headset: root.services?.headset ?? null
    readonly property bool wearsHeadset: root.output && Boolean(root.headset?.worn)

    readonly property var unheard: root.output ? root.services?.unheard ?? null : null

    Component.onCompleted: {
        root.eq?.hold(true);
        root.unheard?.hold(true);
        root.headset?.look();
    }
    Component.onDestruction: {
        root.eq?.hold(false);
        root.unheard?.hold(false);
    }

    title: root.side.title
    settingsText: root.tr("More volume settings")
    settingsPage: "audio"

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

            WText {
                Layout.fillWidth: true
                Layout.leftMargin: 12
                Layout.rightMargin: 12
                visible: text !== ""
                text: root.unheard?.text ?? ""
                textFormat: Text.PlainText
                wrapMode: Text.WordWrap
            }

            WTextButton {
                Layout.leftMargin: 12
                Layout.maximumWidth: contentLayout.width - 24
                visible: text !== ""
                text: root.unheard?.press ?? ""
                onClicked: root.unheard.mend()
            }

            SectionText {
                text: root.side.devicesText
            }

            Repeater {
                model: ScriptModel {
                    values: root.side.devices ?? []
                }

                delegate: WChoiceButton {
                    id: deviceChoice

                    required property var modelData

                    Layout.fillWidth: true
                    icon.name: WIcons.audioDeviceIcon(deviceChoice.modelData)
                    text: deviceChoice.modelData?.name ?? ""
                    checked: deviceChoice.modelData?.isDefault ?? false

                    onClicked: deviceChoice.modelData.use()
                }
            }

            SectionText {
                visible: alsoOn.count > 0
                text: root.tr("Also play on")
            }

            Repeater {
                id: alsoOn

                model: ScriptModel {
                    values: root.output ? root.together?.others ?? [] : []
                }

                delegate: RowLayout {
                    id: also

                    required property var modelData

                    Layout.fillWidth: true
                    Layout.rightMargin: 12

                    WText {
                        Layout.fillWidth: true
                        Layout.leftMargin: 12
                        text: also.modelData?.name ?? ""
                        elide: Text.ElideRight
                    }

                    WSwitch {
                        checked: root.together?.isOn(also.modelData?.id ?? "") ?? false
                        Accessible.name: root.together?.title(also.modelData?.name ?? "") ?? ""
                        onToggled: root.together.setOn(also.modelData.id, checked)
                    }
                }
            }

            WText {
                Layout.fillWidth: true
                Layout.leftMargin: 12
                Layout.rightMargin: 12
                visible: root.output && text !== ""
                text: root.together?.error ?? ""
                color: Looks.colors.subfg
                wrapMode: Text.WordWrap
            }

            WPanelSeparator {
                visible: root.wearsHeadset
                color: Looks.colors.bg2Hover
            }

            SectionText {
                visible: root.wearsHeadset
                text: root.tr("Headset quality")
            }

            WText {
                Layout.fillWidth: true
                Layout.leftMargin: 12
                Layout.rightMargin: 12
                visible: root.wearsHeadset
                text: root.headset?.error || (root.headset?.state(root.headset.worn) ?? "")
                color: Looks.colors.subfg
                wrapMode: Text.WordWrap
            }

            WTextButton {
                Layout.leftMargin: 12
                visible: root.output && Boolean(root.headset?.offersOther)
                text: root.tr("Use the microphone of this computer")
                onClicked: root.headset.useOther()
            }

            Repeater {
                model: root.wearsHeadset ? root.headset.choices : []

                delegate: WChoiceButton {
                    required property var modelData

                    Layout.fillWidth: true
                    text: modelData.text
                    checked: root.headset?.worn?.choice === modelData.value
                    onClicked: root.headset.choose(root.headset.worn.card, modelData.value)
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
                label: root.side.master
                iconName: root.side.icon
                monochrome: true
                volume: root.side.volume ?? 0
                muted: Boolean(root.side.muted)
                onMuteToggled: root.side.toggleMute()
                onVolumeMoved: value => root.side.setVolume(value)
            }

            Repeater {
                model: ScriptModel {
                    values: root.output ? root.together?.alongside ?? [] : []
                }

                delegate: VolumeEntry {
                    id: alongside

                    required property var modelData

                    Layout.fillWidth: true
                    label: alongside.modelData?.name ?? ""
                    iconName: WIcons.audioDeviceIcon(alongside.modelData)
                    monochrome: true
                    volume: alongside.modelData?.volume ?? 0
                    muted: alongside.modelData?.muted ?? false
                    onMuteToggled: alongside.modelData.toggleMute()
                    onVolumeMoved: value => alongside.modelData.setVolume(value)
                }
            }

            Repeater {
                model: ScriptModel {
                    values: root.audio?.streams.filter(s => s.plays === root.output) ?? []
                }

                delegate: VolumeEntry {
                    id: streamEntry

                    required property var modelData

                    Layout.fillWidth: true
                    label: streamEntry.modelData?.name ?? ""
                    iconName: WIcons.audioAppIcon(streamEntry.modelData)
                    monochrome: false
                    volume: streamEntry.modelData?.volume ?? 0
                    muted: streamEntry.modelData?.muted ?? false

                    onMuteToggled: streamEntry.modelData.toggleMute()
                    onVolumeMoved: value => streamEntry.modelData.setVolume(value)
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
