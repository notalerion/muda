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
    readonly property var near: SettingsKit.services?.near ?? null
    readonly property var phone: root.near?.phone ?? null

    spacing: Tokens.spacing.small
    width: Tokens.sizes.bar.networkWidth

    StyledText {
        Layout.topMargin: Tokens.padding.medium
        Layout.fillWidth: true
        elide: Text.ElideRight
        text: root.phone?.name ?? Tr.tr("Phone")
        font: Tokens.font.body.builders.small.weight(Font.Medium).build()
    }

    StyledText {
        Layout.fillWidth: true
        text: root.near?.error || (root.phone ? root.near.lineOf(root.phone) : Tr.tr("No phone is here"))
        color: root.near?.error ? Colours.palette.error : Colours.palette.onSurfaceVariant
        wrapMode: Text.WordWrap
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: Tokens.spacing.small

        TextButton {
            Layout.fillWidth: true
            text: Tr.tr("Open")
            onClicked: {
                root.popouts.hasCurrent = false;
                root.near.open("phone");
            }
        }

        TextButton {
            Layout.fillWidth: true
            visible: Boolean(root.phone?.allowed.findmyphone)
            text: Tr.tr("Ring")
            type: TextButton.Tonal
            onClicked: root.near.ring(root.phone.id)
        }
    }

    StyledText {
        Layout.topMargin: Tokens.spacing.medium
        text: Tr.tr("Who may send to me")
        font: Tokens.font.body.builders.small.weight(Font.Medium).build()
    }

    Flow {
        Layout.fillWidth: true
        spacing: Tokens.spacing.small

        Repeater {
            model: root.near?.visibleChoices ?? []

            TextButton {
                required property var modelData

                type: TextButton.Tonal
                checked: modelData.value === root.near.visible
                text: modelData.text
                onClicked: root.near.setVisible(modelData.value)
            }
        }
    }

    TextButton {
        Layout.fillWidth: true
        Layout.topMargin: Tokens.spacing.small
        text: Tr.tr("Send nearby")
        type: TextButton.Tonal
        onClicked: {
            root.popouts.hasCurrent = false;
            root.near.openSend([]);
        }
    }
}
