// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import qs.modules.nexus
import qs.modules.nexus.common

// Somebody else's account: its type, and removing it
PageBase {
    id: root

    readonly property var accounts: SettingsKit.services?.accounts ?? null
    readonly property var user: root.accounts?.others.find(u => u.uid === root.nState.selectedUser) ?? null
    readonly property bool can: root.user !== null && !root.accounts.busy

    onUserChanged: {
        // Auto close when the account is gone
        if (!root.user)
            root.nState.closeSubPage();
    }

    title: root.user?.fullName || root.user?.name || ""
    isSubPage: true
    Component.onCompleted: {
        if (root.accounts)
            root.accounts.error = "";
    }

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        PersonHead {
            source: root.user?.picture ? `file://${root.user.picture.split("/").map(encodeURIComponent).join("/")}` : ""
            detail: root.user?.name ?? ""
        }

        Group {
            first: true

            ToggleRow {
                disabled: !root.can
                text: Tr.tr("Administrator")
                subtext: Tr.tr("May change this computer and other accounts")
                checked: root.user?.admin ?? false
                onToggled: root.accounts.setAdmin(root.user.uid, checked)
            }

            NavRow {
                visible: Boolean(root.accounts?.limitsOffered(root.user))
                icon: "timer"
                text: Tr.tr("Time limits and programs")
                subtext: root.accounts?.limited(root.user) ? Tr.tr("On") : Tr.tr("For a child: hours, time per day, chosen programs")
                onClicked: {
                    root.accounts.editLimits(root.user);
                    root.nState.openSubPage("accounts/LimitsPage.qml");
                }
            }
        }

        Group {
            title: Tr.tr("Remove")

            ToggleRow {
                id: files

                disabled: !root.can || root.user.here
                text: Tr.tr("Delete the files too")
                subtext: checked ? Tr.tr("Documents, pictures, everything. This cannot be undone") : Tr.tr("The folder of this person stays where it is")
                onToggled: gone.sure = false
            }

            ConfirmRow {
                id: gone

                action: Tr.tr("Remove the account")
                question: files.checked ? Tr.tr("Press again to delete the account and all its files") : Tr.tr("Press again to remove the account")
                subtext: root.user?.here ? Tr.tr("Sign this person out first") : ""
                disabled: !root.can || root.user.here
                onConfirmed: root.accounts.remove(root.user.uid, files.checked)
            }
        }

        // Below the buttons, so that it never moves one under the pointer
        NoteText {
            bad: true
            text: Tr.tr(root.accounts?.error ?? "")
        }
    }
}
