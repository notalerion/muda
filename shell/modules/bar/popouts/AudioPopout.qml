pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import Caelestia.Config
import Caelestia.I18n
import Caelestia.Scheme
import qs.components
import qs.components.containers
import qs.components.controls
import qs.modules.nexus
import qs.services
import qs.utils

Item {
    id: root

    required property PopoutState popouts
    readonly property var audio: SettingsKit.services?.audio ?? null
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
            model: root.audio?.sinks ?? []

            StyledRadioButton {
                required property var modelData

                Layout.fillWidth: true
                ButtonGroup.group: sinks
                checked: modelData.isDefault
                onClicked: modelData.use()
                text: modelData.name
            }
        }

        StyledText {
            Layout.topMargin: Tokens.spacing.medium
            text: Tr.trCtx("Input device", "audio input device")
            font: Tokens.font.body.builders.medium.weight(Font.Medium).build()
        }

        Repeater {
            model: root.audio?.sources ?? []

            StyledRadioButton {
                required property var modelData

                Layout.fillWidth: true
                ButtonGroup.group: sources
                checked: modelData.isDefault
                onClicked: modelData.use()
                text: modelData.name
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

        StyledText {
            Layout.topMargin: Tokens.spacing.medium
            visible: apps.visible
            text: Tr.tr("App volumes")
            font: Tokens.font.body.builders.medium.weight(Font.Medium).build()
        }

        StyledFlickable {
            id: apps

            readonly property real row: Tokens.padding.medium * 3 + Tokens.spacing.large + Tokens.spacing.small

            Layout.fillWidth: true
            implicitHeight: Math.min(Screen.height < 1000 ? 3 : 5, players.count) * apps.row
            visible: players.count > 0
            contentHeight: players.count * apps.row
            interactive: contentHeight > height
            clip: true

            StyledScrollBar.vertical: StyledScrollBar {
                flickable: apps
            }

            Column {
                width: apps.width - (apps.interactive ? Tokens.padding.medium : 0)

                Repeater {
                    id: players

                    model: ScriptModel {
                        values: root.audio?.players ?? []
                    }

                    RowLayout {
                        id: player

                        required property var modelData
                        readonly property bool muted: player.modelData?.muted ?? false

                        width: parent.width
                        height: apps.row
                        spacing: Tokens.spacing.medium

                        IconImage {
                            asynchronous: String(source).startsWith("file:")
                            implicitSize: Tokens.padding.medium * 3
                            source: Icons.getAppIcon(player.modelData?.iconName ?? "", "application-x-executable")
                            opacity: player.muted ? 0.4 : 1
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 0

                            StyledText {
                                Layout.fillWidth: true
                                text: player.modelData?.name ?? ""
                                textFormat: Text.PlainText
                                elide: Text.ElideRight
                            }

                            CustomMouseArea {
                                Layout.fillWidth: true
                                implicitHeight: Tokens.padding.medium * 2

                                onWheel: event => player.modelData.setVolume(player.modelData.volume + Math.sign(event.angleDelta.y) * GlobalConfig.services.audioIncrement)

                                StyledSlider {
                                    anchors.fill: parent
                                    opacity: player.muted ? 0.4 : 1
                                    value: player.modelData?.volume ?? 0
                                    onInteraction: value => player.modelData.setVolume(value)
                                }
                            }
                        }

                        IconButton {
                            type: IconButton.Text
                            icon: Icons.getVolumeIcon(player.modelData?.volume ?? 0, player.muted)
                            onClicked: player.modelData.toggleMute()
                        }
                    }
                }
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

        SettingsButton {
            popouts: root.popouts
            page: "audio"
        }
    }
}
