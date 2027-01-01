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
    readonly property string cancel: Tr.trCtx("Cancel", "button")
    property bool ready: true
    property bool touched: false

    readonly property bool pills: SettingsKit.kit?.bareCards ?? false

    signal accepted

    function takeForm(): void {
        if (root.visible)
            root.nState.openForm = root;
    }

    onVisibleChanged: root.takeForm()
    Component.onCompleted: root.takeForm()
    Component.onDestruction: {
        if (root.nState?.openForm === root)
            root.nState.openForm = null;
    }

    Layout.fillWidth: root.pills
    Layout.alignment: root.pills ? Qt.AlignLeft : Qt.AlignRight
    spacing: Tokens.spacing.small

    KitPart {
        id: ofKit

        name: "FormButtons"
        given: ({ control: root })
    }

    GroupRows {
        Layout.fillWidth: true
        visible: root.pills

        RowButton {
            plainEnd: true
            text: root.accept
            disabled: !root.ready
            onClicked: root.accepted()
        }

        RowButton {
            plainEnd: true
            text: root.cancel
            onClicked: root.nState.closeSubPage()
        }
    }

    TextButton {
        visible: !root.pills && !ofKit.used
        isRound: true
        horizontalPadding: Tokens.padding.extraLarge
        verticalPadding: Tokens.padding.medium
        type: TextButton.Tonal
        text: root.cancel
        onClicked: root.nState.closeSubPage()
    }

    TextButton {
        visible: !root.pills && !ofKit.used
        isRound: true
        horizontalPadding: Tokens.padding.extraLarge
        verticalPadding: Tokens.padding.medium
        disabled: !root.ready
        text: root.accept
        onClicked: root.accepted()
    }
}
