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
    property string action: ""

    signal acted

    Layout.fillWidth: true
    leftPadding: (root.parent as GroupRows)?.joined ? SettingsKit.numberValue("insetWords", 0) : SettingsKit.numberValue("notePadding", Tokens.padding.small)
    rightPadding: Tokens.padding.small
    topPadding: Tokens.spacing.extraSmall
    bottomPadding: SettingsKit.numberValue("noteBelow", Tokens.spacing.small) + (button.active ? button.height + Tokens.spacing.small : 0)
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
        id: button

        readonly property bool setsUp: AppRun.needsRootCopy(root.text)

        x: root.leftPadding
        y: root.height - height - Tokens.spacing.small
        active: root.text !== "" && (button.setsUp || root.action !== "")
        sourceComponent: TextButton {
            type: TextButton.Tonal
            text: button.setsUp ? Tr.tr("Set up") : root.action
            onClicked: button.setsUp ? AppRun.rootCopy() : root.acted()
        }
    }
}
