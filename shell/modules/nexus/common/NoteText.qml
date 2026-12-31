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
import qs.utils

// A sentence between rows; gone when it is empty
StyledText {
    id: root

    property bool bad: false

    Layout.fillWidth: true
    leftPadding: SettingsKit.numberValue("notePadding", Tokens.padding.small)
    rightPadding: Tokens.padding.small
    topPadding: Tokens.spacing.extraSmall
    bottomPadding: Tokens.spacing.small + (setUp.active ? setUp.height + Tokens.spacing.small : 0)
    visible: text !== ""
    color: bad ? SettingsKit.colorValue("danger", Colours.palette.error) : SettingsKit.colorValue("subfg", Colours.palette.onSurfaceVariant)
    font: SettingsKit.active ? Qt.font({
        family: SettingsKit.kit.fontFamily,
        pixelSize: 14
    }) : Tokens.font.body.small
    wrapMode: Text.WordWrap

    RowPlace {
        row: root
    }

    Loader {
        id: setUp

        x: root.leftPadding
        y: root.height - height - Tokens.spacing.small
        active: AppRun.needsRootCopy(root.text)
        sourceComponent: TextButton {
            type: TextButton.Tonal
            text: Tr.tr("Set up")
            onClicked: AppRun.rootCopy()
        }
    }
}
