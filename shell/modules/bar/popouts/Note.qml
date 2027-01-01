// SPDX-License-Identifier: GPL-3.0-or-later
// From: Network.qml, Bluetooth.qml, AudioPopout.qml and Drives.qml beside this, where it stood nine times
import QtQuick
import QtQuick.Layouts
import Caelestia.Scheme
import qs.components

StyledText {
    Layout.fillWidth: true
    visible: text !== ""
    color: Colours.palette.onSurfaceVariant
    wrapMode: Text.Wrap
}
