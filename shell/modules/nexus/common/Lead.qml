// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at the first sentence of care/BackupPage.qml and care/RepairPage.qml, each had it for itself
// The sentence a page begins with
import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.Scheme
import qs.components
import qs.modules.nexus

StyledText {
    property bool bad: false

    Layout.fillWidth: true
    leftPadding: SettingsKit.numberValue("notePadding", Tokens.padding.small)
    bottomPadding: Tokens.spacing.medium
    visible: text !== ""
    textFormat: Text.PlainText
    wrapMode: Text.Wrap
    color: bad ? SettingsKit.colorValue("danger", Colours.palette.error) : SettingsKit.colorValue("fg", Colours.palette.onSurface)
    font: SettingsKit.active ? Qt.font({ family: SettingsKit.kit.fontFamily, pixelSize: 20 }) : Tokens.font.title.medium
}
