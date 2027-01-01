// Adapted from end-4/dots-hyprland (waffle/actionCenter/volumeControl/VolumeControl.qml), GPL-3.0-only.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.pieces
import "../../../styles/windows"

ControlPage {
    id: root

    property bool output: true

    readonly property var audio: root.services?.audio ?? null
    readonly property var devices: (root.output ? root.audio?.sinks : root.audio?.sources) ?? []
    readonly property var together: sound.together

    title: root.output ? root.tr("Sound output") : root.tr("Sound input")
    settingsText: root.tr("More volume settings")
    settingsPage: "audio"

    SoundFacts {
        id: sound

        services: root.output ? root.services : null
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

            PanelNote {
                text: sound.unheard?.text ?? ""
            }

            WTextButton {
                Layout.leftMargin: 12
                Layout.maximumWidth: contentLayout.width - 24
                visible: text !== ""
                text: sound.unheard?.press ?? ""
                onClicked: sound.unheard.mend()
            }

            SectionText {
                text: root.output ? root.tr("Output device") : root.tr("Input device")
            }

            Repeater {
                model: ScriptModel {
                    values: root.devices
                }

                delegate: WChoiceButton {
                    id: deviceChoice

                    required property var modelData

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
                    values: root.together?.others ?? []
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

            PanelNote {
                text: root.together?.error ?? ""
                color: Looks.colors.subfg
            }

            WPanelSeparator {
                visible: sound.headset !== null
                color: Looks.colors.bg2Hover
            }

            SectionText {
                visible: sound.headset !== null
                text: root.tr("Headset quality")
            }

            PanelNote {
                text: sound.headsetText
                color: Looks.colors.subfg
            }

            WTextButton {
                Layout.leftMargin: 12
                visible: Boolean(sound.headset?.offersOther)
                text: root.tr("Use the microphone of this computer")
                onClicked: sound.headset.useOther()
            }

            Choices {
                model: sound.headset?.choices ?? []
                chosen: sound.headset?.worn?.choice
                onPicked: value => sound.headset.choose(sound.headset.worn.card, value)
            }

            WPanelSeparator {
                color: Looks.colors.bg2Hover
            }

            SectionText {
                text: root.tr("Volume mixer")
            }

            VolumeEntry {
                source: root.devices.find(d => d.isDefault) ?? null
                label: root.output ? root.tr("Master output") : root.tr("Microphone")
                iconName: root.output ? WIcons.volumeIcon : WIcons.micIcon
            }

            Repeater {
                model: ScriptModel {
                    values: [...(root.together?.alongside ?? []), ...(root.audio?.streams.filter(s => s.plays === root.output) ?? [])]
                }

                delegate: VolumeEntry {
                    required property var modelData

                    source: modelData
                }
            }

            WPanelSeparator {
                visible: sound.eq !== null
                color: Looks.colors.bg2Hover
            }

            // The equaliser of the output in use
            RowLayout {
                Layout.fillWidth: true
                Layout.rightMargin: 12
                visible: sound.eq !== null

                SectionText {
                    Layout.fillWidth: true
                    text: root.tr("Equaliser")
                }

                WSwitch {
                    checked: Boolean(sound.eq?.on)
                    Accessible.name: root.tr("Equaliser")
                    onToggled: sound.eq.setOn(sound.eq.current, checked)
                }
            }

            Loader {
                Layout.fillWidth: true
                Layout.leftMargin: 12
                Layout.rightMargin: 12
                Layout.preferredHeight: 48
                active: sound.eq !== null
                visible: active
                sourceComponent: sound.eq?.graph ?? null
                onLoaded: {
                    const g = item as Item;
                    g.still = true;
                    g.gains = Qt.binding(() => sound.eq?.gains(sound.eq.current) ?? []);
                    g.lit = Qt.binding(() => Boolean(sound.eq?.on));
                    g.accent = Qt.binding(() => Looks.colors.accent);
                    g.grid = Qt.binding(() => Looks.colors.bg2Hover);
                }
            }

            Choices {
                model: (sound.eq?.presets ?? []).map(p => ({ text: p.name, value: p.id }))
                chosen: sound.preset
                onPicked: value => sound.eq.pick(sound.eq.current, value)
            }
        }
    }
}
