// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import Caelestia.Scheme
import qs.components
import qs.components.controls
import qs.modules.nexus

ColumnLayout {
    id: root

    required property PopoutState popouts
    readonly property var dev: SettingsKit.services?.devices ?? null

    spacing: Tokens.spacing.small
    width: Tokens.sizes.bar.networkWidth

    Repeater {
        model: root.dev?.drives ?? []

        ColumnLayout {
            id: drive

            required property var modelData
            readonly property bool leaving: root.dev.ejecting === drive.modelData.id

            Layout.fillWidth: true
            Layout.topMargin: Tokens.padding.medium
            spacing: Tokens.spacing.small

            StyledText {
                Layout.fillWidth: true
                elide: Text.ElideRight
                text: drive.modelData.name
                font: Tokens.font.body.builders.small.weight(Font.Medium).build()
            }

            StyledText {
                Layout.fillWidth: true
                visible: text !== ""
                wrapMode: Text.WordWrap
                text: root.dev.limitText(drive.modelData)
                color: Colours.palette.m3onSurfaceVariant
                font: Tokens.font.body.small
            }

            Repeater {
                model: drive.modelData.volumes

                TextButton {
                    required property var modelData

                    Layout.fillWidth: true
                    disabled: root.dev.ejecting !== ""
                    type: TextButton.Tonal
                    text: `${Tr.tr("Open %1").arg(root.dev.title(modelData, drive.modelData))}  ${root.dev.size(modelData)}`
                    onClicked: {
                        root.popouts.hasCurrent = false;
                        root.dev.open(modelData.device);
                    }
                }
            }

            TextButton {
                Layout.fillWidth: true
                disabled: root.dev.ejecting !== ""
                text: drive.leaving ? Tr.tr("Do not take it out yet") : Tr.tr("Eject")
                onClicked: root.dev.eject(drive.modelData.id)
            }
        }
    }
}
