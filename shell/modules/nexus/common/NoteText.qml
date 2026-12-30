// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.Scheme
import qs.components
import qs.modules.nexus

// A sentence between rows; gone when it is empty
StyledText {
    property bool bad: false

    Layout.fillWidth: true
    Layout.leftMargin: Tokens.padding.small
    Layout.rightMargin: Tokens.padding.small
    Layout.topMargin: Tokens.spacing.extraSmall
    Layout.bottomMargin: Tokens.spacing.small
    visible: text !== ""
    color: bad ? SettingsKit.colorValue("danger", Colours.palette.error) : SettingsKit.colorValue("subfg", Colours.palette.onSurfaceVariant)
    font: SettingsKit.active ? Qt.font({
        family: SettingsKit.kit.fontFamily,
        pixelSize: 14
    }) : Tokens.font.body.small
    wrapMode: Text.WordWrap
}
