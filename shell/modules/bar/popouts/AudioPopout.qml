pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell.Services.Pipewire
import Caelestia.Config
import Caelestia.I18n
import Caelestia.Scheme
import qs.components
import qs.components.controls
import qs.modules.nexus
import qs.services

Item {
    id: root

    required property PopoutState popouts
    readonly property var eq: SettingsKit.services?.equaliser ?? null

    Component.onCompleted: root.eq?.hold(true)
    Component.onDestruction: root.eq?.hold(false)

    implicitWidth: Tokens.sizes.bar.audioWidth
    implicitHeight: layout.implicitHeight + Tokens.padding.medium * 2

    ButtonGroup {
        id: sinks
    }

    ButtonGroup {
        id: sources
    }

    ColumnLayout {
        id: layout

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        spacing: Tokens.spacing.medium

        StyledText {
            text: Tr.trCtx("Output device", "audio output device")
            font: Tokens.font.body.builders.medium.weight(Font.Medium).build()
        }

        Repeater {
            model: Audio.sinks

            StyledRadioButton {
                id: control

                required property PwNode modelData

                Layout.fillWidth: true
                ButtonGroup.group: sinks
                checked: Audio.sink?.id === modelData.id
                onClicked: Audio.setAudioSink(modelData)
                text: modelData.description
            }
        }

        StyledText {
            Layout.topMargin: Tokens.spacing.medium
            text: Tr.trCtx("Input device", "audio input device")
            font: Tokens.font.body.builders.medium.weight(Font.Medium).build()
        }

        Repeater {
            model: Audio.sources

            StyledRadioButton {
                required property PwNode modelData

                Layout.fillWidth: true
                ButtonGroup.group: sources
                checked: Audio.source?.id === modelData.id
                onClicked: Audio.setAudioSource(modelData)
                text: modelData.description
            }
        }

        StyledText {
            Layout.topMargin: Tokens.spacing.medium
            text: Audio.muted ? Tr.tr("Volume (muted)") : Tr.tr("Volume (%1%)").arg(Math.round(Audio.volume * 100))
            font: Tokens.font.body.builders.medium.weight(Font.Medium).build()
        }

        CustomMouseArea {
            Layout.fillWidth: true
            implicitHeight: Tokens.padding.medium * 3

            onWheel: event => {
                if (event.angleDelta.y > 0)
                    Audio.incrementVolume();
                else if (event.angleDelta.y < 0)
                    Audio.decrementVolume();
            }

            StyledSlider {
                anchors.left: parent.left
                anchors.right: parent.right
                implicitHeight: parent.implicitHeight

                value: Audio.volume
                onInteraction: value => Audio.setVolume(value)
            }
        }

        // The equaliser of the output in use: on or off, the curve, the next preset
        RowLayout {
            Layout.fillWidth: true
            Layout.topMargin: Tokens.spacing.medium
            visible: Boolean(root.eq?.available)
            spacing: Tokens.spacing.small

            StyledText {
                Layout.fillWidth: true
                text: Tr.tr("Equaliser")
                font: Tokens.font.body.builders.medium.weight(Font.Medium).build()
                elide: Text.ElideRight
            }

            StyledSwitch {
                checked: Boolean(root.eq?.on)
                onToggled: root.eq.setOn(root.eq.current, checked)
            }
        }

        Loader {
            Layout.fillWidth: true
            Layout.preferredHeight: 48
            active: Boolean(root.eq?.available)
            visible: active
            sourceComponent: root.eq?.graph ?? null
            onLoaded: {
                const g = item as Item;
                g.still = true;
                g.gains = Qt.binding(() => root.eq?.gains(root.eq.current) ?? []);
                g.lit = Qt.binding(() => Boolean(root.eq?.on));
                g.accent = Qt.binding(() => Colours.palette.primary);
                g.grid = Qt.binding(() => Colours.palette.outlineVariant);
            }
        }

        Flow {
            Layout.fillWidth: true
            visible: Boolean(root.eq?.available)
            spacing: Tokens.spacing.extraSmall

            Repeater {
                model: root.eq?.presets ?? []

                TextButton {
                    required property var modelData

                    type: TextButton.Tonal
                    verticalPadding: Tokens.padding.extraSmall
                    checked: Boolean(root.eq?.on) && root.eq.preset(root.eq.current) === modelData.id
                    text: modelData.name
                    onClicked: root.eq.pick(root.eq.current, modelData.id)
                }
            }
        }

        IconTextButton {
            Layout.fillWidth: true
            Layout.topMargin: Tokens.spacing.medium
            inactiveColour: Colours.palette.primaryContainer
            inactiveOnColour: Colours.palette.onPrimaryContainer
            verticalPadding: Tokens.padding.extraSmall
            text: Tr.tr("Open settings")
            icon: "settings"

            onClicked: root.popouts.detachRequested("audio")
        }
    }
}
