// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import Caelestia.Config
import Caelestia.Scheme
import qs.components
import qs.modules.nexus

// The connected phone with its battery; also while others can see this computer
Column {
    id: root

    required property color colour
    readonly property var near: SettingsKit.services?.near ?? null
    readonly property var phone: root.near?.phone ?? null
    readonly property int level: root.phone?.battery?.level ?? -1

    visible: Boolean(root.phone) || (root.near?.allUntil ?? 0) > 0
    spacing: 0

    MaterialIcon {
        fontStyle: Tokens.font.icon.medium
        anchors.horizontalCenter: parent.horizontalCenter
        text: root.near?.allUntil > 0 ? "wifi_tethering" : "smartphone"
        color: root.colour
        fill: 1
    }

    StyledText {
        anchors.horizontalCenter: parent.horizontalCenter
        visible: root.level >= 0
        text: root.level
        color: root.level <= 15 && !root.phone?.battery?.charging ? Colours.palette.error : root.colour
        font: Tokens.font.label.small
    }
}
