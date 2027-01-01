// SPDX-License-Identifier: GPL-3.0-or-later
// From: slots/{emoji,shortcuts,clipboard}/windows, which each had their own
import QtQuick

WPanelIconButton {
    implicitWidth: 32
    implicitHeight: 32
    iconName: "dismiss"
    iconSize: 12
    genuine: true
    Accessible.name: Looks.tr("Close")
}
