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

    function tr(text: string): string {
        return root.panel.tr(text);
    }

    RecorderChoices {
        id: choices

        panel: root.panel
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

            Repeater {
                model: ["screen", "area", "pause", "mic", "sound"]

                Tile {
                    required property string modelData

                    what: choices.keys[modelData]
                }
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
        Repeater {
            model: ["countdown", "hideNotifications"]

            Choice {
                required property string modelData

                what: choices.all[modelData]
            }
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

            Repeater {
                model: ["folder", "obs", "profile", "theme"]

                Word {
                    required property string modelData
                    readonly property var link: choices.links[modelData]

                    visible: link.there
                    text: link.text
                    onClicked: link.press()
                }
            }
        }
    }

    component Tile: ColumnLayout {
        id: tile

        required property var what

        visible: tile.what.there
        Layout.fillWidth: true
        Layout.preferredWidth: 1
        spacing: Tokens.spacing.extraSmall

        IconButton {
            id: key

            Layout.fillWidth: true
            stateLayer.tab: true
            icon: tile.what.icon
            description: tile.what.text
            disabled: !tile.what.can
            type: tile.what.on ? IconButton.Filled : IconButton.Tonal
            font: Tokens.font.icon.large
            padding: Tokens.padding.medium
            onClicked: tile.what.press()
        }
        StyledText {
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            text: tile.what.text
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
