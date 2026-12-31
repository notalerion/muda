// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import qs.services
import qs.modules.nexus
import qs.modules.nexus.common

// The user's account, how to sign in, and the other accounts
PageBase {
    id: root

    readonly property var accounts: SettingsKit.services?.accounts ?? null
    readonly property var me: root.accounts?.me ?? null
    readonly property bool can: root.accounts?.state === "on" && !root.accounts.busy
    readonly property var fingerNames: ({
            "right-index-finger": Tr.tr("Right index finger"),
            "right-middle-finger": Tr.tr("Right middle finger"),
            "right-thumb": Tr.tr("Right thumb"),
            "left-index-finger": Tr.tr("Left index finger"),
            "left-middle-finger": Tr.tr("Left middle finger"),
            "left-thumb": Tr.tr("Left thumb"),
            "right-ring-finger": Tr.tr("Right ring finger"),
            "right-little-finger": Tr.tr("Right little finger"),
            "left-ring-finger": Tr.tr("Left ring finger"),
            "left-little-finger": Tr.tr("Left little finger")
        })
    readonly property string freeFinger: Object.keys(root.fingerNames).find(f => !(root.accounts?.fingers ?? []).includes(f)) ?? ""

    title: Tr.tr("Accounts")
    Component.onCompleted: root.accounts?.refresh()

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        Connections {
            function onChosen(path: string): void {
                root.nState.newPicture = `file://${path.split("/").map(encodeURIComponent).join("/")}`;
                root.nState.openSubPage("accounts/PicturePage.qml");
            }

            target: root.accounts
            enabled: root.nState.subPageIdxStack.length === 0
        }

        PersonHead {
            size: SettingsKit.active ? 88 : 128
            source: UserPicture.source
            name: root.me?.fullName || SettingsKit.userName
            detail: [root.me?.name, root.me?.admin ? Tr.tr("Administrator") : Tr.tr("Local account")].filter(Boolean).join(" • ")
        }

        NoteText {
            bad: true
            text: root.accounts?.state === "missing" ? Tr.tr("Accounts can be changed here only with the package accountsservice, which is not there or does not run.") : Tr.tr(root.accounts?.error ?? "")
        }

        Group {
            first: true
            title: Tr.tr("Your info")

            InfoRow {
                icon: "photo_library"
                label: Tr.tr("Picture")
                actions: [
                    ...(root.accounts?.camera ? [{ text: Tr.tr("Take a photo"), off: !root.can, run: () => root.accounts.takePhoto() }] : []),
                    { text: Tr.tr("Choose a picture"), off: !root.can, run: () => root.accounts.choosePicture() }
                ]
            }

            TextFieldRow {
                enabled: root.can
                label: Tr.tr("Name")
                subtext: Tr.tr("Shown on the lock and sign-in screens")
                maximumLength: 100
                value: root.me?.fullName ?? ""
                onEditingFinished: value => {
                    if (value.trim() !== "" && value.trim() !== root.me?.fullName)
                        root.accounts.setName(value.trim());
                }
            }

            TextFieldRow {
                enabled: root.can
                label: Tr.tr("Email")
                subtext: Tr.tr("Stays on this computer")
                maximumLength: 100
                value: root.me?.email ?? ""
                onEditingFinished: value => {
                    if (root.me && value.trim() !== root.me.email)
                        root.accounts.setEmail(value.trim());
                }
            }
        }

        Group {
            title: Tr.tr("Sign-in")

            NavRow {
                icon: "key"
                text: Tr.tr("Password")
                subtext: Tr.tr("Change the one you sign in with")
                onClicked: root.nState.openSubPage("accounts/PasswordPage.qml")
            }

            ToggleRow {
                // With a locked disk the start has asked already: the same switch, seen from the other side
                readonly property bool disk: Boolean(root.accounts?.login.disk)

                visible: Boolean(root.accounts?.login.can || root.accounts?.login.why)
                disabled: !root.accounts?.login.can || !root.can
                text: disk ? Tr.tr("Ask for my password after the disk password") : Tr.tr("Sign in automatically")
                subtext: root.accounts?.login.why ? Tr.tr(root.accounts.login.why) : disk ? Tr.tr("Off: the disk password is enough, so whoever knows it also gets into your account") : Tr.tr("Anybody who turns this computer on gets in")
                checked: Boolean(root.accounts?.login.on) !== disk
                onToggled: root.accounts.setLogin(checked !== disk)
            }

            ToggleRow {
                text: Tr.tr("Lock before sleep")
                checked: SettingsData.lockBeforeSleep
                onToggled: SettingsData.setLockBeforeSleep(checked)
            }
        }

        Group {
            visible: Array.isArray(root.accounts?.fingers)
            title: Tr.tr("Fingerprints")

            Repeater {
                model: root.accounts?.fingers ?? []

                ConfirmRow {
                    id: finger

                    required property string modelData

                    icon: "fingerprint"
                    action: root.fingerNames[finger.modelData] ?? finger.modelData
                    question: Tr.tr("Press again to remove it")
                    disabled: !root.can
                    onConfirmed: root.accounts.removeFinger(finger.modelData)
                }
            }

            RowButton {
                visible: root.freeFinger !== ""
                icon: "add"
                text: Tr.tr("Add: %1").arg(root.fingerNames[root.freeFinger] ?? "")
                subtext: root.accounts?.learning ? Tr.tr("Touch the reader again and again: %1").arg(root.accounts.touches) : ""
                disabled: !root.can
                onClicked: root.accounts.addFinger(root.freeFinger)
            }
        }

        Group {
            title: Tr.tr("Other users")

            Repeater {
                model: root.accounts?.others ?? []

                NavRow {
                    id: person

                    required property var modelData

                    icon: "person"
                    text: person.modelData.fullName || person.modelData.name
                    subtext: [person.modelData.name, person.modelData.admin ? Tr.tr("Administrator") : Tr.tr("Local account"), person.modelData.here ? Tr.tr("Signed in") : ""].filter(Boolean).join(" • ")
                    onClicked: {
                        root.nState.selectedUser = person.modelData.uid;
                        root.nState.openSubPage("accounts/UserPage.qml");
                    }
                }
            }

            NavRow {
                icon: "person_add"
                text: Tr.tr("Add an account")
                subtext: Tr.tr("For somebody else on this computer")
                disabled: !root.can
                onClicked: root.nState.openSubPage("accounts/AddUserPage.qml")
            }

            ToggleRow {
                visible: Boolean(root.accounts?.guestOffered)
                disabled: !root.can || !root.accounts.special.can
                text: Tr.tr("Guest account")
                subtext: root.accounts?.special.why ? Tr.tr(root.accounts.special.why) : Tr.tr("Signs in without a password. Files and settings are forgotten at sign-out")
                checked: Boolean(root.accounts?.special.guest)
                onToggled: root.accounts.setGuest(checked)
            }
        }
    }
}
