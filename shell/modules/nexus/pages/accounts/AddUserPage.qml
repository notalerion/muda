// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import Caelestia.Scheme
import qs.components
import qs.components.controls
import qs.services
import qs.modules.nexus
import qs.modules.nexus.common

PageBase {
    id: root

    readonly property var accounts: SettingsKit.services?.accounts ?? null
    property string problem
    // Until somebody writes another one, the user name follows the full name
    property bool ownName: false
    readonly property bool ready: /^[a-z_][a-z0-9_-]*$/.test(user.text) && word.text !== "" && again.text !== "" && !root.accounts?.busy

    function send(): void {
        if (!root.ready)
            return;
        if (word.text !== again.text) {
            root.problem = Tr.tr("The passwords are not the same");
            again.forceActiveFocus();
            return;
        }
        root.problem = "";
        root.accounts.add(user.text, full.text.trim(), word.text, admin.checked, said => {
            if (said.ok)
                root.nState.closeSubPage();
            else
                root.problem = Tr.tr(said.error);
        });
        word.clear();
        again.clear();
    }

    title: Tr.tr("Add an account")
    isSubPage: true

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.large

        StyledTextField {
            id: full

            Layout.fillWidth: true
            Layout.topMargin: Tokens.spacing.extraSmall
            leadingIcon: "badge"
            maximumLength: 100
            placeholderText: Tr.tr("Full name")
            onTextEdited: {
                if (!root.ownName)
                    user.text = text.trim().split(/\s+/)[0].normalize("NFD").toLowerCase().replace(/[^a-z0-9_-]/g, "").replace(/^[^a-z_]+/, "").slice(0, 31);
            }
            onAccepted: user.forceActiveFocus()
        }

        StyledTextField {
            id: user

            Layout.fillWidth: true
            leadingIcon: "person"
            maximumLength: 31
            placeholderText: Tr.tr("User name")
            validate: /^[a-z_][a-z0-9_-]*$/
            supportingText: Tr.tr("Small letters and numbers. It cannot be changed later")
            errorText: Tr.tr("Only small letters, numbers, - and _, and a letter first")
            onTextEdited: root.ownName = text !== ""
            onAccepted: word.forceActiveFocus()
        }

        StyledTextField {
            id: word

            Layout.fillWidth: true
            leadingIcon: "key"
            echoMode: TextInput.Password
            placeholderText: Tr.tr("Password")
            onAccepted: again.forceActiveFocus()
        }

        StyledTextField {
            id: again

            Layout.fillWidth: true
            leadingIcon: "key"
            echoMode: TextInput.Password
            placeholderText: Tr.tr("Password again")
            onAccepted: root.send()
        }

        ToggleRow {
            id: admin

            first: true
            last: true
            text: Tr.tr("Administrator")
            subtext: Tr.tr("May change this computer and other accounts")
        }

        NoteText {
            bad: root.problem !== ""
            text: root.problem || (root.accounts?.busy ? Tr.tr("One moment...") : "")
        }

        FormButtons {
            nState: root.nState
            accept: Tr.tr("Add")
            ready: root.ready
            onAccepted: root.send()
        }
    }
}
