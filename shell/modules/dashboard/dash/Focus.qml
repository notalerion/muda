// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at prototype/profiles/slots/notifications/windows/FocusRow.qml (the same service, the look of Windows)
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

    property int minutes: 25
    readonly property var service: SettingsKit.services?.notifications ?? null
    readonly property bool running: Boolean(root.service?.focusText)

    visible: root.service !== null
    spacing: Tokens.spacing.extraSmall

    StyledText {
        Layout.alignment: Qt.AlignHCenter
        text: !root.running ? Tr.tr("Focus") : root.service.onBreak ? Tr.tr("Break") : Tr.tr("Focusing")
        color: Colours.palette.onSurfaceVariant
        font: Tokens.font.label.small
    }

    StyledText {
        Layout.alignment: Qt.AlignHCenter
        text: root.running ? root.service.focusText : `${root.minutes}m`
        color: root.running ? Colours.palette.primary : Colours.palette.onSurface
        font: Tokens.font.body.builders.medium.weight(Font.Medium).build()
    }

    RowLayout {
        Layout.alignment: Qt.AlignHCenter
        spacing: Tokens.spacing.extraSmall

        IconButton {
            visible: !root.running
            type: IconButton.Text
            isRound: true
            icon: "remove"
            font: Tokens.font.icon.small
            disabled: root.minutes <= 5
            Accessible.name: Tr.tr("Less time")
            onClicked: root.minutes -= 5
        }

        IconButton {
            isRound: true
            icon: root.running ? "stop" : "play_arrow"
            font: Tokens.font.icon.small
            Accessible.name: root.running ? Tr.tr("End session") : Tr.tr("Focus")
            onClicked: root.running ? root.service.endFocus() : root.service.startFocus(root.minutes)
        }

        IconButton {
            visible: !root.running
            type: IconButton.Text
            isRound: true
            icon: "add"
            font: Tokens.font.icon.small
            disabled: root.minutes >= 240
            Accessible.name: Tr.tr("More time")
            onClicked: root.minutes += 5
        }
    }
}
