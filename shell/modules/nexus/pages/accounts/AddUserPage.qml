// SPDX-License-Identifier: GPL-3.0-or-later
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
    property string problem
    // Until somebody writes another one, the user name follows the full name
    property bool ownName: false
    readonly property bool ready: Boolean(root.accounts?.nameAllowed(user.text)) && word.text !== "" && again.text !== "" && !root.accounts?.busy

    function send(): void {
        if (!root.ready)
            return;
        root.problem = "";
        root.accounts.add({ name: user.text, fullName: full.text, password: word.text, again: again.text, admin: admin.checked }, said => {
            if (said.ok)
                return root.nState.closeSubPage();
            root.problem = Tr.tr(said.error);
            if (said.again)
                return again.takeKeys();
            word.clear();
            again.clear();
        });
    }

    title: Tr.tr("Add an account")
    isSubPage: true

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.large

        Group {
            first: true

            TextFieldRow {
                id: full

                maximumLength: 100
                label: Tr.tr("Full name")
                onValueEdited: value => {
                    if (!root.ownName)
                        user.write(root.accounts?.nameFrom(value) ?? "");
                }
                onAccepted: user.takeKeys()
            }

            TextFieldRow {
                id: user

                maximumLength: 31
                label: Tr.tr("User name")
                subtext: Tr.tr("Small letters and numbers. It cannot be changed later")
                errorText: Tr.tr("Only small letters, numbers, - and _, and a letter first")
                validate: name => name === "" || Boolean(root.accounts?.nameAllowed(name))
                onValueEdited: value => root.ownName = value !== ""
                onAccepted: word.takeKeys()
            }

            TextFieldRow {
                id: word

                secret: true
                label: Tr.tr("Password")
                onAccepted: again.takeKeys()
            }

            TextFieldRow {
                id: again

                secret: true
                label: Tr.tr("Password again")
                onAccepted: root.send()
            }

            ToggleRow {
                id: admin

                text: Tr.tr("Administrator")
                subtext: Tr.tr("May change this computer and other accounts")
            }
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
