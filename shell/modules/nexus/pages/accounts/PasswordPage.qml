// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import qs.modules.nexus
import qs.modules.nexus.common

// Old, new, again. The fields are emptied after every answer
PageBase {
    id: root

    readonly property var accounts: SettingsKit.services?.accounts ?? null
    property string problem
    property bool done: false
    readonly property bool ready: next.text !== "" && again.text !== "" && !root.accounts?.busy

    function send(): void {
        if (!root.ready)
            return;
        root.done = false;
        if (next.text !== again.text) {
            root.problem = Tr.tr("The new passwords are not the same");
            again.takeKeys();
            return;
        }
        root.problem = "";
        root.accounts.changePassword(old.text, next.text, Boolean(root.accounts.login.disk) && disk.checked, said => {
            root.done = said.ok;
            root.problem = !said.ok ? Tr.tr(said.error) : said.disk ? `${Tr.tr("Your password was changed. Use the new one the next time you sign in.")} ${Tr.tr(said.disk)}` : "";
        });
        old.clear();
        next.clear();
        again.clear();
    }

    title: Tr.tr("Change your password")
    isSubPage: true

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.large

        Group {
            first: true

            TextFieldRow {
                id: old

                enabled: !root.accounts?.busy
                secret: true
                label: Tr.tr("Current password")
                onAccepted: next.takeKeys()
            }

            TextFieldRow {
                id: next

                enabled: !root.accounts?.busy
                secret: true
                label: Tr.tr("New password")
                onAccepted: again.takeKeys()
            }

            TextFieldRow {
                id: again

                enabled: !root.accounts?.busy
                secret: true
                label: Tr.tr("New password again")
                onAccepted: root.send()
            }

            ToggleRow {
                id: disk

                visible: Boolean(root.accounts?.login.disk)
                text: Tr.tr("Change the password of the disk too (asks for the new one)")
                checked: true
            }
        }

        NoteText {
            bad: root.problem !== ""
            text: root.problem || (root.done ? Tr.tr("Your password was changed. Use the new one the next time you sign in.") : root.accounts?.busy ? Tr.tr("One moment...") : "")
        }

        FormButtons {
            nState: root.nState
            accept: Tr.tr("Change")
            ready: root.ready
            onAccepted: root.send()
        }
    }
}
