// SPDX-License-Identifier: GPL-3.0-or-later
// From: PasswordPage.qml beside it
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import qs.modules.nexus
import qs.modules.nexus.common

PageBase {
    id: root

    readonly property var accounts: SettingsKit.services?.accounts ?? null
    readonly property string plug: root.accounts?.keys?.plug ?? ""
    property string problem
    readonly property bool ready: name.text.trim() !== "" && (!number.visible || number.text !== "") && Boolean(root.accounts?.canAddKey)

    function send(): void {
        if (!root.ready)
            return;
        root.problem = "";
        root.accounts.addKey(name.text, number.text, said => {
            number.clear();
            if (said.ok)
                root.nState.closeSubPage();
            else
                root.problem = Tr.tr(said.error);
        });
    }

    onPlugChanged: number.clear()

    title: Tr.tr("Add a security key")
    isSubPage: true
    Component.onCompleted: root.accounts?.watchKeys(true)
    Component.onDestruction: {
        root.accounts?.stopLearning();
        root.accounts?.watchKeys(false);
    }

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.large

        NoteText {
            text: root.accounts?.keyWarning ?? ""
        }

        Group {
            first: true

            TextFieldRow {
                id: name

                enabled: !root.accounts?.busy
                label: Tr.tr("Name of the key")
                maximumLength: 40
                value: Tr.tr("Security key")
                onAccepted: number.visible ? number.takeKeys() : root.send()
            }

            TextFieldRow {
                id: number

                visible: Boolean(root.accounts?.keys?.number)
                enabled: !root.accounts?.busy
                secret: true
                label: Tr.tr("PIN of the key")
                onAccepted: root.send()
            }
        }

        NoteText {
            text: root.accounts?.keyWaits ? Tr.tr("Touch your security key") : ""
        }

        NoteText {
            bad: true
            text: root.problem || (root.accounts?.keyWaits ? "" : root.accounts?.keyTrouble ?? "")
        }

        FormButtons {
            nState: root.nState
            accept: Tr.tr("Add")
            ready: root.ready
            onAccepted: root.send()
        }
    }
}
