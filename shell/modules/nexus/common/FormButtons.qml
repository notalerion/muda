// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import qs.components.controls
import qs.modules.nexus

// Cancel and the button that sends a form, as under "Add network"
RowLayout {
    id: root

    required property NexusState nState
    property string accept
    property bool ready: true

    signal accepted

    Layout.alignment: Qt.AlignRight
    spacing: Tokens.spacing.small

    TextButton {
        isRound: true
        horizontalPadding: Tokens.padding.extraLarge
        verticalPadding: Tokens.padding.medium
        type: TextButton.Tonal
        text: Tr.trCtx("Cancel", "button")
        onClicked: root.nState.closeSubPage()
    }

    TextButton {
        isRound: true
        horizontalPadding: Tokens.padding.extraLarge
        verticalPadding: Tokens.padding.medium
        disabled: !root.ready
        text: root.accept
        onClicked: root.accepted()
    }
}
