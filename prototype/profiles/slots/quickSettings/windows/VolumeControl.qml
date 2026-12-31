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
            use: id => root.audio.setSink(id),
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
            use: id => root.audio.setSource(id),
            master: root.tr("Microphone"),
            icon: WIcons.micIcon,
            volume: root.audio?.micVolume,
            muted: root.audio?.micMuted,
            toggleMute: () => root.audio.toggleMicMute(),
            setVolume: value => root.audio.setMicVolume(value)
        })

    Component.onCompleted: root.eq?.hold(true)
    Component.onDestruction: root.eq?.hold(false)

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

            SectionText {
                text: root.side.devicesText
            }

            Repeater {
                model: ScriptModel {
                    values: root.side.devices ?? []
                    objectProp: "id"
                }

                delegate: WChoiceButton {
                    id: deviceChoice

                    required property var modelData

                    Layout.fillWidth: true
                    icon.name: WIcons.audioDeviceIcon(deviceChoice.modelData)
                    text: String(deviceChoice.modelData?.name ?? deviceChoice.modelData?.id ?? "")
                    checked: Boolean(deviceChoice.modelData?.isDefault ?? false)

                    onClicked: root.side.use(deviceChoice.modelData.id)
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
                    values: root.output ? root.audio?.streams ?? [] : []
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

                    onMuteToggled: root.audio.toggleStreamMute(streamEntry.modelData.id)
                    onVolumeMoved: value => root.audio.setStreamVolume(streamEntry.modelData.id, value)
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
