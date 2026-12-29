// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

Page {
    id: root

    readonly property var accounts: root.services?.accounts ?? null
    readonly property bool can: root.accounts?.state === "on" && !root.accounts.busy

    Component.onCompleted: root.accounts?.refresh()

    Connections {
        target: root.accounts

        function onChosen(path: string): void {
            photo.file = `file://${path.split("/").map(encodeURIComponent).join("/")}`;
            photo.open();
        }
    }

    AccountHeader { page: root }

    AccountError { page: root }

    Heading {
        page: root
        topPadding: 0
        text: root.tr("Adjust your photo")
    }
    ButtonRow {
        page: root
        visible: Boolean(root.accounts?.camera)
        enabled: root.can
        icon: "camera"
        title: root.tr("Take a photo")
        button: root.tr("Open camera")
        onPressed: root.accounts.takePhoto()
    }
    ButtonRow {
        page: root
        enabled: root.can
        icon: "folder"
        title: root.tr("Choose a file")
        button: root.tr("Browse files")
        onPressed: root.accounts.choosePicture()
    }

    Heading {
        page: root
        text: root.tr("Account settings")
    }
    ButtonRow {
        page: root
        enabled: root.can
        icon: "person"
        title: root.tr("Name")
        sub: root.accounts?.me?.fullName || root.services?.system?.displayName || ""
        button: root.tr("Change")
        onPressed: words.ask("name")
    }
    ButtonRow {
        page: root
        enabled: root.can
        icon: "mail"
        title: root.tr("Email")
        sub: root.accounts?.me?.email || root.tr("None")
        button: root.accounts?.me?.email ? root.tr("Change") : root.tr("Add")
        onPressed: words.ask("email")
    }

    Dialog {
        id: words

        property string what: "name"

        function ask(what: string): void {
            words.what = what;
            field.text = (what === "name" ? root.accounts.me?.fullName : root.accounts.me?.email) ?? "";
            words.open();
            field.input.forceActiveFocus();
        }

        function save(): void {
            if (words.what === "name")
                root.accounts.setName(field.text.trim());
            else
                root.accounts.setEmail(field.text.trim());
        }

        page: root
        title: words.what === "name" ? root.tr("Change your name") : root.tr("Your email address")
        accept: root.tr("Save")
        ready: words.what === "email" || field.text.trim() !== ""
        onAccepted: words.save()

        Field {
            id: field

            page: root
            width: parent.width
            label: words.what === "name" ? root.tr("Full name") : root.tr("Email")
            hint: words.what === "name" ? "" : "someone@example.com"
            input.maximumLength: 100
            onAccepted: {
                if (!words.ready)
                    return;
                words.save();
                words.close();
            }
        }
        Label {
            page: root
            width: parent.width
            topPadding: 8
            soft: true
            font.pixelSize: 12
            wrapMode: Text.WordWrap
            text: words.what === "name" ? root.tr("Shown in Start and on the sign-in screen. The name of your folder stays.") : root.tr("Stays on this device.")
        }
    }

    Dialog {
        id: photo

        property string file: ""

        page: root
        title: root.tr("Adjust your photo")
        accept: root.tr("Done")
        stays: true
        ready: Boolean(crop.item?.ready)
        onClosed: photo.file = ""
        onAccepted: crop.item.save(file => {
            photo.close();
            if (file !== "")
                root.accounts.setPicture(file);
        })

        Loader {
            id: crop

            anchors.horizontalCenter: parent.horizontalCenter
            source: photo.file !== "" ? root.accounts.cropper : ""
            onLoaded: item.source = photo.file
        }
        ErrorLabel {
            page: root
            width: parent.width
            text: crop.item?.failed ? root.tr("This picture cannot be read") : ""
        }
        LevelRow {
            page: root
            width: parent.width
            drawCard: false
            title: root.tr("Zoom")
            level: ((crop.item?.zoom ?? 1) - 1) / 4
            onMoved: v => {
                if (crop.item)
                    crop.item.zoom = 1 + v * 4;
            }
        }
        Label {
            page: root
            width: parent.width
            soft: true
            font.pixelSize: 12
            horizontalAlignment: Text.AlignHCenter
            text: root.tr("Drag the picture to move it")
        }
    }
}
