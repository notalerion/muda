// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

Page {
    id: root

    readonly property var accounts: root.services?.accounts ?? null
    readonly property bool can: root.accounts?.state === "on" && !root.accounts.busy

    function called(user: var): string {
        return user?.fullName || user?.name || "";
    }

    Component.onCompleted: root.accounts?.refresh()
    Component.onDestruction: {
        if (root.accounts)
            root.accounts.draft = null;
    }

    AccountError { page: root }

    Heading {
        page: root
        topPadding: 0
        text: root.tr("Other users")
    }
    LinkRow {
        page: root
        enabled: root.can
        arrow: false
        icon: "people_add"
        title: root.tr("Add other user")
        onOpened: fresh.ask()

        PushButton {
            page: root
            anchors.right: parent.right
            anchors.rightMargin: 16
            anchors.verticalCenter: parent.verticalCenter
            enabled: root.can
            primary: true
            text: root.tr("Add account")
            onClicked: fresh.ask()
        }
    }
    Repeater {
        model: root.accounts?.others ?? []

        Expander {
            id: person

            required property var modelData
            readonly property string place: person.modelData.picture

            page: root
            title: root.called(person.modelData)
            sub: [person.modelData.name, person.modelData.admin ? root.tr("Administrator") : root.tr("Local account"), person.modelData.here ? root.tr("Signed in") : ""].filter(Boolean).join(" · ")

            Face {
                parent: person
                x: 14
                y: 20
                width: 28
                height: 28
                picture: person.place ? `file://${person.place.split("/").map(encodeURIComponent).join("/")}` : ""
            }
            InnerRow {
                page: root
                title: root.tr("Account options")

                PushButton {
                    page: root
                    anchors.right: parent.right
                    anchors.rightMargin: 16
                    anchors.verticalCenter: parent.verticalCenter
                    enabled: root.can
                    text: root.tr("Change account type")
                    onClicked: kind.ask(person.modelData)
                }
            }
            InnerRow {
                page: root
                visible: root.accounts.limitsOffered(person.modelData)
                title: root.tr("Time limits and programs")
                sub: root.accounts.limited(person.modelData) ? root.tr("On") : root.tr(root.accounts.special.why)

                PushButton {
                    page: root
                    anchors.right: parent.right
                    anchors.rightMargin: 16
                    anchors.verticalCenter: parent.verticalCenter
                    visible: root.accounts.draft?.name !== person.modelData.name
                    text: root.tr("Choose")
                    onClicked: root.accounts.editLimits(person.modelData)
                }
            }
            Loader {
                width: parent?.width ?? 0
                active: root.accounts?.draft?.name === person.modelData.name
                visible: active
                sourceComponent: LimitsRows { page: root }
            }
            InnerRow {
                page: root
                title: root.tr("Account and data")
                sub: person.modelData.here ? root.tr("Sign this person out first") : ""

                PushButton {
                    page: root
                    anchors.right: parent.right
                    anchors.rightMargin: 16
                    anchors.verticalCenter: parent.verticalCenter
                    enabled: root.can && !person.modelData.here
                    text: root.tr("Remove")
                    onClicked: gone.ask(person.modelData)
                }
            }
        }
    }
    Label {
        page: root
        visible: root.accounts?.state === "on" && root.accounts.others.length === 0
        topPadding: 8
        soft: true
        text: root.tr("Nobody else has an account on this device")
    }
    Heading {
        page: root
        visible: guest.visible
        text: root.tr("Guest")
    }
    SwitchRow {
        id: guest

        page: root
        visible: Boolean(root.accounts?.guestOffered)
        icon: "person"
        enabled: root.can && root.accounts.special.can
        title: root.tr("Guest account")
        sub: root.accounts?.special.why ? root.tr(root.accounts.special.why) : root.tr("Signs in without a password. Files and settings are forgotten at sign-out")
        on: Boolean(root.accounts?.special.guest)
        onMoved: v => root.accounts.setGuest(v)
    }

    Dialog {
        id: kind

        property var user: null
        property bool admin: false

        function ask(user: var): void {
            kind.user = user;
            kind.admin = user.admin;
            kind.open();
        }

        page: root
        title: root.tr("Change account type")
        accept: root.tr("OK")
        onAccepted: {
            if (kind.admin !== kind.user.admin)
                root.accounts.setAdmin(kind.user.uid, kind.admin);
        }

        Label {
            page: root
            width: parent.width
            text: root.called(kind.user)
            bottomPadding: 8
        }
        ComboRow {
            page: root
            width: parent.width
            title: root.tr("Account type")
            choices: [{ text: root.tr("Administrator"), value: true }, { text: root.tr("Standard user"), value: false }]
            value: kind.admin
            onPicked: v => kind.admin = v
        }
    }

    Dialog {
        id: gone

        property var user: null
        property bool files: false

        function ask(user: var): void {
            gone.user = user;
            gone.files = false;
            gone.open();
        }

        page: root
        title: root.tr("Delete account and data?")
        accept: gone.files ? root.tr("Delete account and files") : root.tr("Delete account")
        onAccepted: root.accounts.remove(gone.user.uid, gone.files)

        Label {
            page: root
            width: parent.width
            wrapMode: Text.WordWrap
            bottomPadding: 8
            text: root.tr("%1 will no longer be able to sign in to this device.").arg(root.called(gone.user))
        }
        CheckRow {
            page: root
            width: parent.width
            title: root.tr("Keep the files")
            sub: root.tr("The folder of this person stays where it is")
            on: !gone.files
            onClicked: gone.files = false
        }
        CheckRow {
            page: root
            width: parent.width
            title: root.tr("Delete the files")
            sub: root.tr("Documents, pictures, everything. This cannot be undone")
            on: gone.files
            onClicked: gone.files = true
        }
    }

    Dialog {
        id: fresh

        property bool admin: false
        property string problem: ""

        function ask(): void {
            fresh.admin = false;
            fresh.open();
            full.input.forceActiveFocus();
        }

        function send(): void {
            if (!fresh.ready)
                return;
            if (word.text !== again.text) {
                fresh.problem = root.tr("The passwords are not the same");
                again.input.forceActiveFocus();
                return;
            }
            fresh.problem = "";
            root.accounts.add(user.text.trim(), full.text.trim(), word.text, fresh.admin, said => {
                if (said.ok)
                    fresh.close();
                else
                    fresh.problem = root.tr(said.error);
            });
        }

        page: root
        title: root.tr("Create a user for this device")
        accept: root.tr("Add account")
        stays: true
        ready: user.text.trim() !== "" && word.text !== "" && again.text !== "" && root.can
        onAccepted: fresh.send()
        onClosed: {
            full.text = user.text = word.text = again.text = "";
            fresh.problem = "";
        }

        Column {
            width: parent.width
            spacing: 12
            enabled: root.can

            Field {
                id: full

                page: root
                width: parent.width
                label: root.tr("Full name")
                onAccepted: user.input.forceActiveFocus()
                // Until somebody writes another one
                onTextChanged: {
                    if (!user.input.activeFocus)
                        user.text = full.text.trim().split(/\s+/)[0].normalize("NFD").toLowerCase().replace(/[^a-z0-9_-]/g, "").replace(/^[^a-z_]+/, "").slice(0, 31);
                }
            }
            Field {
                id: user

                page: root
                width: parent.width
                label: root.tr("User name")
                wrong: text !== "" && !/^[a-z_][a-z0-9_-]*$/.test(text)
                onAccepted: word.input.forceActiveFocus()
            }
            Field {
                id: word

                page: root
                width: parent.width
                secret: true
                label: root.tr("Password")
                onAccepted: again.input.forceActiveFocus()
            }
            Field {
                id: again

                page: root
                width: parent.width
                secret: true
                wrong: text !== "" && !word.text.startsWith(text)
                label: root.tr("Confirm password")
                onAccepted: fresh.send()
            }
            CheckRow {
                page: root
                width: parent.width
                title: root.tr("Administrator")
                sub: root.tr("May change this device and other accounts")
                on: fresh.admin
                onClicked: fresh.admin = !fresh.admin
            }
            ErrorLabel {
                page: root
                width: parent.width
                text: fresh.problem
            }
        }
    }
}
