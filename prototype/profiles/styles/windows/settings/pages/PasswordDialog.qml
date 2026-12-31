// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

// Old, new, again. It closes only when the system took the new one
Dialog {
    id: root

    readonly property var accounts: root.page?.services?.accounts ?? null
    property string problem: ""
    property bool done: false
    // Why the disk still has the old one
    property string diskProblem: ""

    function ask(): void {
        root.done = false;
        root.open();
        old.input.forceActiveFocus();
    }

    function forget(): void {
        old.text = next.text = again.text = "";
        root.problem = "";
    }

    function send(): void {
        if (!root.ready)
            return;
        if (root.done) {
            root.close();
            return;
        }
        root.problem = "";
        root.accounts.changePassword({ old: old.text, new: next.text, again: again.text, disk: disk.on }, said => {
            if (said.again) {
                root.problem = root.page.tr(said.error);
                again.input.forceActiveFocus();
                return;
            }
            root.forget();
            root.done = said.ok;
            root.diskProblem = said.disk ? root.page.tr(said.disk) : "";
            if (!said.ok) {
                root.problem = root.page.tr(said.error);
                old.input.forceActiveFocus();
            }
        });
    }

    title: root.page?.tr("Change your password") ?? ""
    accept: root.done ? root.page.tr("Finish") : root.page?.tr("Change") ?? ""
    stays: true
    ready: root.done || next.text !== "" && again.text !== "" && !root.accounts?.busy
    onAccepted: root.send()
    onClosed: root.forget()

    Column {
        width: parent.width
        spacing: 12
        visible: !root.done
        enabled: !root.accounts?.busy

        Field {
            id: old

            page: root.page
            width: parent.width
            secret: true
            label: root.page?.tr("Current password") ?? ""
            onAccepted: next.input.forceActiveFocus()
        }
        Field {
            id: next

            page: root.page
            width: parent.width
            secret: true
            label: root.page?.tr("New password") ?? ""
            onAccepted: again.input.forceActiveFocus()
        }
        Field {
            id: again

            page: root.page
            width: parent.width
            secret: true
            wrong: text !== "" && !next.text.startsWith(text)
            label: root.page?.tr("Confirm password") ?? ""
            onAccepted: root.send()
        }
        CheckRow {
            id: disk

            page: root.page
            width: parent.width
            visible: Boolean(root.accounts?.login.disk)
            on: true
            title: root.page?.tr("Change the password of the disk too (asks for the new one)") ?? ""
            onClicked: on = !on
        }
        ErrorLabel {
            page: root.page
            width: parent.width
            text: root.problem
        }
    }
    Label {
        page: root.page
        width: parent.width
        visible: root.done
        wrapMode: Text.WordWrap
        text: [root.page?.tr("Your password was changed. Use the new one the next time you sign in.") ?? "", root.diskProblem].join("\n").trim()
    }
}
