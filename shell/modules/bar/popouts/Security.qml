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
    readonly property var security: SettingsKit.services?.security ?? null

    spacing: Tokens.spacing.small
    width: Tokens.sizes.bar.networkWidth
    Component.onCompleted: root.security?.refresh()

    StyledText {
        Layout.topMargin: Tokens.padding.medium
        text: Tr.tr("Security")
        font: Tokens.font.body.builders.small.weight(Font.Medium).build()
    }

    StyledText {
        Layout.fillWidth: true
        Layout.bottomMargin: Tokens.spacing.small
        text: root.security?.error || root.security?.sentence || ""
        color: root.security?.error || root.security?.trouble ? Colours.palette.error : Colours.palette.onSurfaceVariant
        wrapMode: Text.WordWrap
    }

    Repeater {
        model: root.security?.modes ?? []

        StyledRect {
            id: row

            required property var modelData
            readonly property bool chosen: row.modelData.name === root.security?.mode

            Layout.fillWidth: true
            implicitHeight: line.implicitHeight + Tokens.padding.medium * 2
            radius: Tokens.rounding.full
            color: row.chosen ? Colours.palette.primary : Colours.tPalette.surfaceContainer
            opacity: root.security?.busy ? 0.6 : 1

            StateLayer {
                color: row.chosen ? Colours.palette.onPrimary : Colours.palette.onSurface
                disabled: Boolean(root.security?.busy)
                onClicked: root.security.setMode(row.modelData.name)
            }

            RowLayout {
                id: line

                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.margins: Tokens.padding.large
                spacing: Tokens.spacing.medium

                MaterialIcon {
                    text: row.modelData.icon
                    color: row.chosen ? Colours.palette.onPrimary : Colours.palette.onSurface
                    fill: row.chosen ? 1 : 0
                }

                StyledText {
                    Layout.fillWidth: true
                    text: row.modelData.title
                    color: row.chosen ? Colours.palette.onPrimary : Colours.palette.onSurface
                }
            }
        }
    }

    StyledText {
        Layout.fillWidth: true
        Layout.topMargin: Tokens.spacing.small
        visible: (root.security?.left ?? 0) > 0
        text: Tr.tr("Does the internet still work? %1 s").arg(root.security?.left ?? 0)
        wrapMode: Text.WordWrap
    }

    RowLayout {
        visible: (root.security?.left ?? 0) > 0
        spacing: Tokens.spacing.small

        TextButton {
            Layout.fillWidth: true
            text: Tr.tr("Undo")
            type: TextButton.Tonal
            onClicked: root.security.back()
        }

        TextButton {
            Layout.fillWidth: true
            text: Tr.tr("Keep")
            onClicked: root.security.keep()
        }
    }

    TextButton {
        Layout.fillWidth: true
        Layout.topMargin: Tokens.spacing.small
        text: Tr.tr("Open settings")
        type: TextButton.Tonal
        onClicked: {
            root.popouts.hasCurrent = false;
            SettingsKit.services?.session?.openSettings("security");
        }
    }
}
