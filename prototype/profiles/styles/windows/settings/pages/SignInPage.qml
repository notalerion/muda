// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

Page {
    id: root

    readonly property var accounts: root.services?.accounts ?? null
    readonly property var fingerNames: ["right-index-finger", "right-middle-finger", "right-thumb", "left-index-finger", "left-middle-finger", "left-thumb"]
    readonly property var freeFingers: root.fingerNames.filter(f => !(root.accounts?.fingers ?? []).includes(f))

    function fingerText(name: string): string {
        return root.tr(({
                "right-index-finger": "Right index finger",
                "right-middle-finger": "Right middle finger",
                "right-ring-finger": "Right ring finger",
                "right-little-finger": "Right little finger",
                "right-thumb": "Right thumb",
                "left-index-finger": "Left index finger",
                "left-middle-finger": "Left middle finger",
                "left-ring-finger": "Left ring finger",
                "left-little-finger": "Left little finger",
                "left-thumb": "Left thumb"
            })[name] ?? name);
    }

    Component.onCompleted: root.accounts?.refresh()

    AccountError { page: root }

    Heading {
        page: root
        topPadding: 0
        text: root.tr("Ways to sign in")
    }
    Expander {
        page: root
        visible: Array.isArray(root.accounts?.fingers)
        icon: "fingerprint"
        title: root.tr("Fingerprint recognition")
        sub: root.accounts?.learning ? root.tr("Touch the reader again and again: %1").arg(root.accounts.touches) : root.tr("Unlock with your finger")

        Repeater {
            model: root.accounts?.fingers ?? []

            InnerRow {
                id: known

                required property string modelData

                page: root
                title: root.fingerText(known.modelData)

                PushButton {
                    page: root
                    anchors.right: parent.right
                    anchors.rightMargin: 16
                    anchors.verticalCenter: parent.verticalCenter
                    enabled: !root.accounts.busy
                    text: root.tr("Remove")
                    onClicked: root.accounts.removeFinger(known.modelData)
                }
            }
        }
        InnerRow {
            page: root
            visible: root.freeFingers.length > 0
            title: root.fingerText(root.freeFingers[0] ?? "")
            sub: root.tr("Not set up")

            PushButton {
                page: root
                anchors.right: parent.right
                anchors.rightMargin: 16
                anchors.verticalCenter: parent.verticalCenter
                enabled: !root.accounts?.busy
                text: root.tr("Set up")
                onClicked: root.accounts.addFinger(root.freeFingers[0])
            }
        }
    }
    Expander {
        page: root
        icon: "key"
        title: root.tr("Password")
        sub: root.tr("Sign in with your account's password")
        open: true

        InnerRow {
            page: root
            title: root.tr("You're all set up")

            PushButton {
                page: root
                anchors.right: parent.right
                anchors.rightMargin: 16
                anchors.verticalCenter: parent.verticalCenter
                enabled: !root.accounts?.busy
                text: root.tr("Change")
                onClicked: password.ask()
            }
        }
    }

    Heading {
        page: root
        text: root.tr("Additional settings")
    }
    SwitchRow {
        page: root
        visible: Boolean(root.accounts?.login.can || root.accounts?.login.why)
        enabled: Boolean(root.accounts?.login.can) && !root.accounts.busy
        icon: "person"
        // With a locked disk the start has asked already: the same switch, seen from the other side
        readonly property bool disk: Boolean(root.accounts?.login.disk)

        title: disk ? root.tr("Ask for my password after the disk password") : root.tr("Sign in automatically")
        sub: root.accounts?.login.why ? root.tr(root.accounts.login.why) : disk ? root.tr("Off: the disk password is enough, so whoever knows it also gets into your account") : root.tr("After the start, without a password. Anybody who turns this device on gets in")
        on: Boolean(root.accounts?.login.on) !== disk
        onMoved: v => root.accounts.setLogin(v !== disk)
    }
    LockRows { page: root }

    PasswordDialog {
        id: password

        page: root
    }
}
