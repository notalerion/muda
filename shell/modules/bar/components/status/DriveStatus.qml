// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import Caelestia.Config
import qs.components
import qs.modules.nexus

// While a drive is in that can be taken out
MaterialIcon {
    required property color colour

    visible: (SettingsKit.services?.devices?.drives.length ?? 0) > 0
    fontStyle: Tokens.font.icon.medium
    text: "usb"
    color: colour
}
