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
            again.forceActiveFocus();
            return;
        }
        root.problem = "";
        root.accounts.changePassword(old.text, next.text, disk.visible && disk.checked, said => {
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

        StyledTextField {
            id: old

            Layout.fillWidth: true
            Layout.topMargin: Tokens.spacing.extraSmall
            enabled: !root.accounts?.busy
            leadingIcon: "key"
            echoMode: TextInput.Password
            placeholderText: Tr.tr("Current password")
            onAccepted: next.forceActiveFocus()
        }

        StyledTextField {
            id: next

            Layout.fillWidth: true
            enabled: !root.accounts?.busy
            leadingIcon: "lock"
            echoMode: TextInput.Password
            placeholderText: Tr.tr("New password")
            onAccepted: again.forceActiveFocus()
        }

        StyledTextField {
            id: again

            Layout.fillWidth: true
            enabled: !root.accounts?.busy
            leadingIcon: "lock"
            echoMode: TextInput.Password
            placeholderText: Tr.tr("New password again")
            onAccepted: root.send()
        }

        ToggleRow {
            id: disk

            Layout.fillWidth: true
            first: true
            last: true
            visible: Boolean(root.accounts?.login.disk)
            text: Tr.tr("Change the password of the disk too (asks for the new one)")
            checked: true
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
