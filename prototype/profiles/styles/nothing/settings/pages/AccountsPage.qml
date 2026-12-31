// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import ".."

// Your picture and name, how to sign in, the other accounts. Forms open in their row
Column {
    id: root

    property var kit: null
    property var nState: null
    property var sys: null
    property var services: null

    readonly property var accounts: root.services?.accounts ?? null
    readonly property bool can: root.accounts?.state === "on" && !root.accounts.busy
    // Which form is open: "", name, email, picture, password, add or the uid of somebody
    property string opened: ""
    property string problem: ""
    property string picked: ""

    spacing: 18

    function tr(text: string): string {
        return root.kit ? root.kit.tr(text) : text;
    }

    function called(user: var): string {
        return user?.fullName || user?.name || "";
    }

    function turn(what: string): void {
        root.problem = "";
        for (const entry of [old, next, again, addWord, addAgain, addFull, addUser])
            entry.text = "";
        addAdmin.on = false;
        fullName.text = root.accounts.me?.fullName ?? "";
        address.text = root.accounts.me?.email ?? "";
        root.opened = root.opened === what ? "" : what;
        const first = ({ name: fullName, email: address, password: old, add: addFull })[root.opened];
        first?.input.forceActiveFocus();
    }

    function sendPassword(): void {
        if (next.text === "" || root.accounts.busy)
            return;
        root.problem = next.text === again.text ? "" : root.tr("The new passwords are not the same");
        if (root.problem !== "")
            return;
        root.accounts.changePassword(old.text, next.text, disk.visible && disk.on, said => {
            if (said.ok && !said.disk)
                root.turn("password");
            else
                root.problem = said.ok ? `${root.tr("Your password was changed. Use the new one the next time you sign in.")} ${root.tr(said.disk)}` : root.tr(said.error);
        });
    }

    function sendAccount(): void {
        if (addWord.text === "" || addUser.text.trim() === "" || !root.can)
            return;
        root.problem = addWord.text === addAgain.text ? "" : root.tr("The passwords are not the same");
        if (root.problem !== "")
            return;
        root.accounts.add(addUser.text.trim(), addFull.text.trim(), addWord.text, addAdmin.on, said => {
            if (said.ok)
                root.turn("add");
            else
                root.problem = root.tr(said.error);
        });
    }

    Component.onCompleted: root.accounts?.refresh()
    Component.onDestruction: {
        if (root.accounts)
            root.accounts.draft = null;
    }

    Connections {
        target: root.accounts

        function onChosen(path: string): void {
            root.picked = `file://${path.split("/").map(encodeURIComponent).join("/")}`;
            root.opened = "picture";
        }
    }

    Group {
        kit: root.kit
        title: root.tr("You")

        Item {
            width: parent?.width ?? 0
            height: 116

            Rectangle {
                id: ring

                anchors.verticalCenter: parent.verticalCenter
                width: 88
                height: 88
                radius: 44
                color: root.kit?.inputBg ?? "#0a0a0a"
                border.width: 1
                border.color: root.kit?.inputBorder ?? "#2a2a2a"

                SettingsIcon {
                    anchors.centerIn: parent
                    visible: face.status !== Image.Ready
                    size: 40
                    name: "person"
                    color: root.kit?.fg ?? "#f2f2f2"
                    accentColor: root.kit?.accent ?? "#d71921"
                }
                Image {
                    id: face

                    anchors.fill: parent
                    anchors.margins: 4
                    source: root.sys?.avatar ?? ""
                    sourceSize: Qt.size(200, 200)
                    fillMode: Image.PreserveAspectCrop
                    visible: false
                }
                Rectangle {
                    id: circle

                    anchors.fill: face
                    radius: width / 2
                    layer.enabled: true
                    visible: false
                }
                MultiEffect {
                    anchors.fill: face
                    visible: face.status === Image.Ready
                    source: face
                    maskEnabled: true
                    maskSource: circle
                }
            }
            Column {
                anchors.left: ring.right
                anchors.leftMargin: 18
                anchors.right: parent.right
                anchors.rightMargin: 18
                anchors.verticalCenter: parent.verticalCenter
                spacing: 4

                Text {
                    width: parent.width
                    text: root.called(root.accounts?.me) || root.services?.system?.displayName || ""
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    color: root.kit?.fg ?? "#f2f2f2"
                    font.family: root.kit?.fontFamily ?? "Space Grotesk"
                    font.pixelSize: 22
                }
                Text {
                    width: parent.width
                    text: [root.services?.system?.user, root.accounts?.me ? (root.accounts.me.admin ? root.tr("Administrator") : root.tr("Standard user")) : ""].filter(Boolean).join(" · ")
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    color: root.kit?.subfg ?? "#8c8c8c"
                    font.family: root.kit?.monoFont ?? "Space Mono"
                    font.pixelSize: 12
                }
            }
        }
        Line {
            kit: root.kit
            visible: sub !== ""
            title: root.tr("Not possible")
            sub: root.accounts?.error ? root.tr(root.accounts.error) : root.accounts?.state === "missing" ? root.tr("Accounts cannot be changed here: the package accountsservice is missing or does not run.") : ""
            bad: true
        }
        Line {
            kit: root.kit
            icon: "photo_library"
            title: root.tr("Picture")
            actions: [
                ...(root.accounts?.camera ? [{ text: root.tr("Take a photo"), off: !root.can, run: () => root.accounts.takePhoto() }] : []),
                { text: root.tr("Choose a file"), off: !root.can, run: () => root.accounts.choosePicture() }
            ]
        }
        Column {
            width: parent?.width ?? 0
            visible: root.opened === "picture"

            Loader {
                id: crop

                anchors.horizontalCenter: parent.horizontalCenter
                source: root.opened === "picture" ? root.accounts.cropper : ""
                onLoaded: item.source = Qt.binding(() => root.picked)
            }
            Line {
                kit: root.kit
                title: crop.item?.failed ? root.tr("This picture cannot be read") : root.tr("Drag to move, wheel to zoom")
                bad: Boolean(crop.item?.failed)
                actions: [
                    { text: root.tr("Cancel"), run: () => root.turn("picture") },
                    {
                        text: root.tr("Done"),
                        off: !crop.item?.ready,
                        run: () => crop.item.save(file => {
                            root.turn("picture");
                            if (file !== "")
                                root.accounts.setPicture(file);
                        })
                    }
                ]
            }
        }
        Line {
            kit: root.kit
            icon: "edit"
            title: root.tr("Name")
            sub: root.accounts?.me?.fullName ?? ""
            actions: [{ text: root.tr("Change"), off: !root.can, run: () => root.turn("name") }]
        }
        Entry {
            id: fullName

            kit: root.kit
            visible: root.opened === "name"
            title: root.tr("Full name")
            onAccepted: {
                if (text.trim() === "")
                    return;
                root.accounts.setName(text.trim());
                root.turn("name");
            }
        }
        Line {
            kit: root.kit
            title: root.tr("Email")
            sub: root.accounts?.me?.email || root.tr("None")
            actions: [{ text: root.tr("Change"), off: !root.can, run: () => root.turn("email") }]
        }
        Entry {
            id: address

            kit: root.kit
            visible: root.opened === "email"
            title: root.tr("Email")
            onAccepted: {
                root.accounts.setEmail(text.trim());
                root.turn("email");
            }
        }
    }

    Group {
        kit: root.kit
        title: root.tr("Sign in")

        Line {
            kit: root.kit
            icon: "lock"
            title: root.tr("Password")
            actions: [{ text: root.opened === "password" ? root.tr("Cancel") : root.tr("Change"), off: Boolean(root.accounts?.busy), run: () => root.turn("password") }]
        }
        Column {
            width: parent?.width ?? 0
            visible: root.opened === "password"

            Entry {
                id: old

                kit: root.kit
                secret: true
                title: root.tr("Current password")
                onAccepted: next.input.forceActiveFocus()
            }
            Entry {
                id: next

                kit: root.kit
                secret: true
                title: root.tr("New password")
                onAccepted: again.input.forceActiveFocus()
            }
            Entry {
                id: again

                kit: root.kit
                secret: true
                wrong: text !== "" && !next.text.startsWith(text)
                title: root.tr("Confirm password")
                onAccepted: root.sendPassword()
            }
            Toggle {
                id: disk

                kit: root.kit
                visible: Boolean(root.accounts?.login.disk)
                on: true
                title: root.tr("Change the password of the disk too (asks for the new one)")
                onMoved: v => on = v
            }
            Line {
                kit: root.kit
                title: root.problem
                bad: true
                actions: [{ text: root.tr("Save"), off: next.text === "" || Boolean(root.accounts?.busy), run: () => root.sendPassword() }]
            }
        }
        Repeater {
            model: root.accounts?.fingers ?? []

            Line {
                id: known

                required property string modelData

                kit: root.kit
                title: root.tr("Fingerprint")
                sub: known.modelData.replace(/-/g, " ")
                actions: [{ text: root.tr("Remove"), off: root.accounts.busy, run: () => root.accounts.removeFinger(known.modelData) }]
            }
        }
        Line {
            readonly property string free: ["right-index-finger", "left-index-finger", "right-thumb", "left-thumb"].find(f => !(root.accounts?.fingers ?? []).includes(f)) ?? ""

            kit: root.kit
            visible: Array.isArray(root.accounts?.fingers) && free !== ""
            title: root.tr("Add a fingerprint")
            sub: root.accounts?.learning ? root.tr("Touch the reader again and again: %1").arg(root.accounts.touches) : free.replace(/-/g, " ")
            actions: [{ text: root.tr("Set up"), off: Boolean(root.accounts?.busy), run: () => root.accounts.addFinger(free) }]
        }
        Toggle {
            kit: root.kit
            visible: Boolean(root.accounts?.login.can || root.accounts?.login.why)
            enabled: Boolean(root.accounts?.login.can) && !root.accounts.busy
            // With a locked disk the start has asked already: the same switch, seen from the other side
            readonly property bool disk: Boolean(root.accounts?.login.disk)

            title: disk ? root.tr("Ask for my password after the disk password") : root.tr("Sign in automatically")
            sub: root.accounts?.login.why ? root.tr(root.accounts.login.why) : disk ? root.tr("Off: the disk password is enough, so whoever knows it also gets into your account") : root.tr("After the start, without a password. Anybody who turns this device on gets in")
            on: Boolean(root.accounts?.login.on) !== disk
            onMoved: v => root.accounts.setLogin(v !== disk)
        }
        Choice {
            kit: root.kit
            visible: Boolean(root.sys?.idleEntry("lock"))
            title: root.tr("Lock after")
            choices: [60, 120, 300, 600, 900, 1800, 3600, 0].map(s => ({ text: s === 0 ? root.tr("Never") : s === 60 ? root.tr("1 minute") : s === 3600 ? root.tr("1 hour") : root.tr("%1 minutes").arg(s / 60), value: s }))
            value: root.sys?.idleTime("lock") ?? 0
            otherText: root.tr("%1 minutes").arg(Math.round((root.sys?.idleTime("lock") ?? 0) / 60))
            onPicked: v => root.sys.setIdleTime("lock", v)
        }
        Toggle {
            kit: root.kit
            title: root.tr("Lock before sleep")
            on: Boolean(root.sys?.lockBeforeSleep)
            onMoved: v => root.sys.setLockBeforeSleep(v)
        }
    }

    Group {
        kit: root.kit
        title: root.tr("Others")

        Repeater {
            model: root.accounts?.others ?? []

            Column {
                id: person

                required property var modelData
                property bool files: false
                readonly property string key: String(person.modelData.uid)

                width: parent?.width ?? 0

                Line {
                    kit: root.kit
                    icon: "person"
                    clickable: true
                    title: root.called(person.modelData)
                    sub: person.modelData.name
                    value: person.modelData.admin ? root.tr("Administrator") : root.tr("Standard user")
                    onClicked: {
                        person.files = false;
                        root.turn(person.key);
                    }
                }
                Column {
                    width: parent.width
                    visible: root.opened === person.key

                    Toggle {
                        kit: root.kit
                        enabled: root.can
                        title: root.tr("Administrator")
                        on: person.modelData.admin
                        onMoved: v => root.accounts.setAdmin(person.modelData.uid, v)
                    }
                    Line {
                        kit: root.kit
                        visible: root.accounts.limitsOffered(person.modelData) && root.accounts.draft?.name !== person.modelData.name
                        title: root.tr("Time limits and programs")
                        value: root.accounts.limited(person.modelData) ? root.tr("On") : ""
                        actions: [{ text: root.tr("Choose"), run: () => root.accounts.editLimits(person.modelData) }]
                    }
                    Loader {
                        width: parent.width
                        active: root.opened === person.key && root.accounts?.draft?.name === person.modelData.name
                        visible: active
                        sourceComponent: LimitsRows {
                            kit: root.kit
                            services: root.services
                        }
                    }
                    Toggle {
                        kit: root.kit
                        enabled: root.can && !person.modelData.here
                        title: root.tr("Keep the files when removing")
                        on: !person.files
                        onMoved: v => person.files = !v
                    }
                    Line {
                        kit: root.kit
                        title: person.modelData.here ? root.tr("Signed in") : root.tr("Remove %1?").arg(root.called(person.modelData))
                        sub: person.modelData.here ? root.tr("Sign this person out first") : person.files ? root.tr("Documents, pictures, everything. This cannot be undone") : root.tr("The folder of this person stays where it is")
                        bad: person.files
                        actions: [{ text: person.files ? root.tr("Remove with files") : root.tr("Remove"), off: !root.can || person.modelData.here, run: () => root.accounts.remove(person.modelData.uid, person.files) }]
                    }
                }
            }
        }
        Toggle {
            kit: root.kit
            visible: Boolean(root.accounts?.guestOffered)
            enabled: root.can && root.accounts.special.can
            title: root.tr("Guest account")
            sub: root.accounts?.special.why ? root.tr(root.accounts.special.why) : root.tr("Signs in without a password. Files and settings are forgotten at sign-out")
            on: Boolean(root.accounts?.special.guest)
            onMoved: v => root.accounts.setGuest(v)
        }
        Line {
            kit: root.kit
            icon: "add_circle"
            title: root.tr("Add account")
            sub: root.accounts?.state === "on" && root.accounts.others.length === 0 ? root.tr("Nobody else has an account on this device") : ""
            actions: [{ text: root.opened === "add" ? root.tr("Cancel") : root.tr("Add"), off: !root.can, run: () => root.turn("add") }]
        }
        Column {
            width: parent?.width ?? 0
            visible: root.opened === "add"

            Entry {
                id: addFull

                kit: root.kit
                title: root.tr("Full name")
                onAccepted: addUser.input.forceActiveFocus()
            }
            Entry {
                id: addUser

                kit: root.kit
                wrong: text !== "" && !/^[a-z_][a-z0-9_-]*$/.test(text)
                title: root.tr("User name")
                onAccepted: addWord.input.forceActiveFocus()
            }
            Entry {
                id: addWord

                kit: root.kit
                secret: true
                title: root.tr("Password")
                onAccepted: addAgain.input.forceActiveFocus()
            }
            Entry {
                id: addAgain

                kit: root.kit
                secret: true
                wrong: text !== "" && !addWord.text.startsWith(text)
                title: root.tr("Confirm password")
                onAccepted: root.sendAccount()
            }
            Toggle {
                id: addAdmin

                kit: root.kit
                title: root.tr("Administrator")
                onMoved: v => on = v
            }
            Line {
                kit: root.kit
                title: root.problem
                bad: true
                actions: [{ text: root.tr("Add account"), off: !root.can || addUser.text === "" || addWord.text === "", run: () => root.sendAccount() }]
            }
        }
    }
}
