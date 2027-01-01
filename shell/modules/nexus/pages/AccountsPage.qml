// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import qs.services
import qs.utils
import qs.modules.nexus
import qs.modules.nexus.common

// The user's account, how to sign in, and the other accounts
PageBase {
    id: root

    readonly property var accounts: SettingsKit.services?.accounts ?? null
    readonly property var walkAway: SettingsKit.services?.walkAway ?? null
    readonly property var me: root.accounts?.me ?? null
    readonly property bool can: Boolean(root.accounts?.can)

    title: Tr.tr("Accounts")
    Component.onCompleted: {
        root.accounts?.refresh();
        root.accounts?.watchKeys(true);
        root.walkAway?.hold(true);
    }
    Component.onDestruction: {
        root.accounts?.stopLearning();
        root.accounts?.watchKeys(false);
        root.walkAway?.hold(false);
    }

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        Connections {
            function onChosen(path: string): void {
                root.nState.newPicture = Paths.address(path);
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
            id: pageNote

            bad: true
            text: root.accounts?.trouble ?? ""
        }

        Group {
            first: pageNote.text === ""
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
                onEditingFinished: value => root.accounts.setName(value)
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

            RowButton {
                icon: "lock"
                text: Tr.tr("Lock now")
                subtext: Tr.tr("Your apps stay open")
                onClicked: SettingsKit.services.session.lock()
            }

            ToggleRow {
                // With a locked disk the start has asked already: the same switch, seen from the other side
                readonly property bool disk: Boolean(root.accounts?.login.disk)

                visible: Boolean(root.accounts?.login.can || root.accounts?.login.why)
                disabled: !root.accounts?.login.can || !root.can
                icon.name: "lock"
                text: disk ? Tr.tr("Ask for my password after the disk password") : Tr.tr("Sign in automatically")
                subtext: root.accounts?.login.why ? Tr.tr(root.accounts.login.why) : disk ? Tr.tr("Off: the disk password is enough, so whoever knows it also gets into your account") : Tr.tr("Anybody who turns this computer on gets in")
                checked: Boolean(root.accounts?.login.on) !== disk
                onToggled: root.accounts.setLogin(checked !== disk)
            }

            ToggleRow {
                icon.name: "lock"
                text: Tr.tr("Lock before sleep")
                checked: SettingsData.lockBeforeSleep
                onToggled: SettingsData.setLockBeforeSleep(checked)
            }

            PickRow {
                page: root
                enabled: Boolean(root.walkAway?.locks)
                icon: "lock"
                label: Tr.tr("Lock when this goes away")
                subtext: root.walkAway?.state ?? ""
                choices: root.walkAway?.choices ?? []
                value: root.walkAway?.chosen ?? ""
                onPicked: value => root.walkAway.choose(value)
            }

            NoteText {
                text: root.walkAway?.chosen ? root.walkAway.rule : ""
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
                    action: root.accounts.fingerNames[finger.modelData] ?? finger.modelData
                    question: Tr.tr("Press again to remove it")
                    disabled: !root.can
                    onConfirmed: root.accounts.removeFinger(finger.modelData)
                }
            }

            RowButton {
                visible: Boolean(root.accounts?.freeFinger)
                icon: "add"
                text: Tr.tr("Add: %1").arg(root.accounts?.fingerNames[root.accounts.freeFinger] ?? "")
                subtext: root.accounts?.learning ? Tr.tr("Touch the reader again and again: %1").arg(root.accounts.touches) : ""
                disabled: !root.can
                onClicked: root.accounts.addFinger(root.accounts.freeFinger)
            }
        }

        Group {
            visible: Boolean(root.accounts?.keys)
            title: Tr.tr("Security keys")

            Repeater {
                model: root.accounts?.keys?.taught ?? []

                ConfirmRow {
                    id: taught

                    required property var modelData

                    icon: "security_key"
                    action: root.accounts.keyName(taught.modelData)
                    question: Tr.tr("Press again to remove it")
                    subtext: root.accounts.keyGoing
                    disabled: !root.can
                    onConfirmed: root.accounts.removeKey(taught.modelData.id)
                }
            }

            NavRow {
                icon: "add"
                text: Tr.tr("Add a security key")
                subtext: root.accounts?.keyTrouble || Tr.tr("Unlock with a touch instead of the password")
                disabled: !root.accounts?.canAddKey
                onClicked: root.nState.openSubPage("accounts/KeyPage.qml")
            }
        }

        Group {
            title: Tr.tr("Your things")

            NavRow {
                icon: "backup"
                text: Tr.tr("Backup")
                subtext: SettingsKit.services?.care?.target ? SettingsKit.services.care.sentence : Tr.tr("Back up your files, restore, previous versions")
                onClicked: root.nState.openSubPage("care/BackupPage.qml")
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
                    text: root.accounts.called(person.modelData)
                    subtext: root.accounts.about(person.modelData).join(" • ")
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
                icon.name: "people_add"
                text: Tr.tr("Guest account")
                subtext: root.accounts?.special.why ? Tr.tr(root.accounts.special.why) : Tr.tr("Signs in without a password. Files and settings are forgotten at sign-out")
                checked: Boolean(root.accounts?.special.guest)
                onToggled: root.accounts.setGuest(checked)
            }
        }
    }
}
