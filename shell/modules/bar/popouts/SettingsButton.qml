// SPDX-License-Identifier: GPL-3.0-or-later
// From: Network.qml, Bluetooth.qml and AudioPopout.qml beside this, where it stood three times
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import Caelestia.Scheme
import qs.components.controls

IconTextButton {
    required property PopoutState popouts
    required property string page

    Layout.fillWidth: true
    Layout.topMargin: Tokens.spacing.medium
    inactiveColour: Colours.palette.primaryContainer
    inactiveOnColour: Colours.palette.onPrimaryContainer
    verticalPadding: Tokens.padding.extraSmall
    text: Tr.tr("Open settings")
    icon: "settings"
    onClicked: popouts.detachRequested(page)
}
