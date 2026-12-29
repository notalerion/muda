// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.Scheme
import qs.components

// A sentence between rows; gone when it is empty
StyledText {
    property bool bad: false

    Layout.fillWidth: true
    Layout.leftMargin: Tokens.padding.small
    Layout.rightMargin: Tokens.padding.small
    Layout.topMargin: Tokens.spacing.extraSmall
    Layout.bottomMargin: Tokens.spacing.small
    visible: text !== ""
    color: bad ? Colours.palette.error : Colours.palette.onSurfaceVariant
    wrapMode: Text.WordWrap
}
