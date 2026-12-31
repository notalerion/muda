// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

// Credential Manager: what programs keep in the keyring. Names only; a password after your own, for 15 seconds
Page {
    id: root

    readonly property var privacy: root.services?.privacy ?? null
    readonly property var words: Qt.locale(root.services?.i18n?.locale ?? "")
    readonly property var found: {
        const q = search.text.trim().toLowerCase();
        return (root.privacy?.secrets ?? []).filter(s => `${s.label} ${s.user} ${s.where}`.toLowerCase().includes(q));
    }
    property string openId: ""
    property int shown: 40

    onFoundChanged: root.shown = 40
    Component.onCompleted: root.privacy?.loadSecrets()
    Component.onDestruction: root.privacy?.hide()

    Label {
        page: root
        width: root.width
        bottomPadding: 12
        soft: true
        wrapMode: Text.Wrap
        text: root.privacy?.noKeyring ? root.tr("No program that keeps passwords is running. GNOME Keyring, KWallet and KeePassXC can do it.") : root.tr("View and delete the sign-in information that your apps have saved for websites, networks and programs.")
    }
    ButtonRow {
        page: root
        visible: Boolean(root.privacy?.locked)
        icon: "lock"
        title: root.tr("The keyring is locked")
        sub: root.tr("It asks for its own password")
        button: root.tr("Unlock")
        ready: !root.privacy?.busy
        onPressed: root.privacy.unlock()
    }
    ErrorLabel {
        page: root
        width: root.width
        text: ask.opened ? "" : root.privacy?.error ?? ""
    }
    SearchBox {
        id: search

        visible: (root.privacy?.secrets?.length ?? 0) > 8
        page: root
        hint: root.tr("Search")
    }
    Heading {
        page: root
        visible: !root.privacy?.noKeyring
        topPadding: 12
        text: root.tr("Credentials")
    }
    Label {
        page: root
        visible: !root.privacy?.noKeyring && root.found.length === 0
        soft: true
        text: root.privacy?.secrets ? root.tr("No credentials") : root.tr("One moment...")
    }
    Repeater {
        model: root.found.slice(0, root.shown)

        Expander {
            id: entry

            required property var modelData
            readonly property bool readable: root.privacy.shownId === entry.modelData.id

            page: root
            icon: "key"
            title: entry.modelData.label || root.tr("Without a name")
            sub: entry.modelData.user
            value: entry.modelData.changed > 0 ? new Date(entry.modelData.changed).toLocaleDateString(root.words, Locale.ShortFormat) : ""
            open: root.openId === entry.modelData.id
            onOpenChanged: {
                if (open)
                    root.openId = modelData.id;
                else if (root.openId === modelData.id)
                    root.openId = "";
            }

            InnerRow {
                page: root
                title: root.tr("Internet or network address, or app")

                Label {
                    anchors.right: parent.right
                    anchors.rightMargin: 16
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.min(implicitWidth, 250)
                    page: root
                    soft: true
                    text: entry.modelData.where || "-"
                }
            }
            InnerRow {
                page: root
                title: root.tr("User name")

                Label {
                    anchors.right: parent.right
                    anchors.rightMargin: 16
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.min(implicitWidth, 250)
                    page: root
                    soft: true
                    text: entry.modelData.user || "-"
                }
            }
            InnerRow {
                page: root
                title: root.tr("Password")
                sub: entry.readable ? root.tr("Hides after 15 seconds") : ""

                Row {
                    anchors.right: parent.right
                    anchors.rightMargin: 16
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 12

                    Label {
                        anchors.verticalCenter: parent.verticalCenter
                        page: root
                        visible: !entry.readable
                        text: "••••••••"
                    }
                    Link {
                        anchors.verticalCenter: parent.verticalCenter
                        page: root
                        text: entry.readable ? root.tr("Hide") : root.tr("Show")
                        onClicked: {
                            if (entry.readable) {
                                root.privacy.hide();
                            } else {
                                ask.wanted = entry.modelData.id;
                                ask.open();
                            }
                        }
                    }
                }
            }
            // Whole, however long it is
            TextEdit {
                x: 58
                width: parent.width - 74
                visible: entry.readable
                bottomPadding: 12
                readOnly: true
                selectByMouse: true
                textFormat: TextEdit.PlainText
                wrapMode: TextEdit.WrapAnywhere
                text: entry.readable ? root.privacy.shownText : ""
                color: root.kit?.fg ?? "#ffffff"
                selectionColor: root.kit?.accent ?? "#4cc2ff"
                font.family: "monospace"
                font.pixelSize: 14

                HoverHandler {
                    cursorShape: Qt.IBeamCursor
                }
            }
            Item {
                width: parent.width
                height: 56

                PushButton {
                    anchors.right: parent.right
                    anchors.rightMargin: 16
                    anchors.verticalCenter: parent.verticalCenter
                    page: root
                    text: root.tr("Remove")
                    onClicked: {
                        gone.entry = entry.modelData;
                        gone.open();
                    }
                }
            }
        }
    }
    PushButton {
        page: root
        visible: root.found.length > root.shown
        text: root.tr("Show more")
        onClicked: root.shown += 60
    }

    Dialog {
        id: ask

        property string wanted: ""

        page: root
        stays: true
        title: root.tr("Enter your password")
        accept: root.tr("OK")
        ready: password.text !== "" && !root.privacy?.checking
        onOpened: {
            root.privacy.error = "";
            password.text = "";
            password.input.forceActiveFocus();
        }
        onClosed: password.text = ""
        onAccepted: {
            root.privacy.reveal(ask.wanted, password.text);
            password.text = "";
        }

        Label {
            page: root
            width: parent.width
            wrapMode: Text.Wrap
            text: root.tr("The password you sign in with. The saved one is then shown for 15 seconds.")
        }
        Field {
            id: password

            page: root
            width: parent.width
            secret: true
            hint: root.tr("Password")
            onAccepted: {
                if (ask.ready)
                    ask.accepted();
            }
        }
        ErrorLabel {
            page: root
            width: parent.width
            text: root.privacy?.error ?? ""
        }
    }
    Connections {
        target: root.privacy

        function onShownIdChanged(): void {
            if (root.privacy.shownId !== "")
                ask.close();
        }
    }

    Dialog {
        id: gone

        property var entry: null

        page: root
        title: root.tr("Remove this credential?")
        accept: root.tr("Remove")
        onAccepted: root.privacy.removeSecret(gone.entry.id)

        Label {
            page: root
            width: parent.width
            wrapMode: Text.Wrap
            text: root.tr("%1: the app that saved it will ask you again.").arg(gone.entry?.label ?? "")
        }
    }
}
