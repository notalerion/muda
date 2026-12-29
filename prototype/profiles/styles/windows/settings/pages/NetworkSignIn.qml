// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

// Inside of the sign-in window: user name and password, "More", and the question about the certificate.
// sign: services/NetworkSignIn.qml of the shell
Item {
    id: root

    property var kit: null
    property var services: null
    property var sign: null
    readonly property bool asksTrust: root.sign?.kind === "certificate"
    readonly property var cat: root.sign?.cat ?? null
    readonly property string method: root.cat?.method ?? ways.value
    readonly property bool byCertificate: root.method === "tls"
    readonly property bool good: root.byCertificate ? root.cat !== null && (!root.cat.needsKeyPassword || keyWord.text !== "") || key.path !== "" && user.text !== "" : (user.text !== "" || Boolean(root.cat?.user)) && (word.text !== "" || root.cat?.needsPassword === false)

    implicitHeight: body.implicitHeight + 48 + 80

    function send(trust: string): void {
        if (!root.good || root.sign.busy)
            return;
        root.sign.submit({
            user: user.text.trim(),
            password: word.text,
            method: ways.value,
            inner: inner.value,
            anonymous: anonymous.text.trim(),
            domain: domain.text.trim(),
            trust: trust || (ca.path !== "" ? "file" : ""),
            ca: ca.path,
            key: key.path,
            keyPassword: keyWord.text,
            autoconnect: automatic.on
        });
    }

    Page {
        id: sheet

        kit: root.kit
        services: root.services
        width: 432
        visible: false
    }

    Column {
        id: body

        x: 24
        y: 24
        width: parent.width - 48
        spacing: 14

        Label {
            page: sheet
            width: parent.width
            font.pixelSize: 20
            font.weight: Font.DemiBold
            wrapMode: Text.Wrap
            text: root.asksTrust ? sheet.tr("Continue connecting?") : root.sign?.name ?? ""
            textFormat: Text.PlainText
        }

        // ---- The certificate is not known: what it means, and three ways ----
        Column {
            width: parent.width
            visible: root.asksTrust
            spacing: 14

            Label {
                page: sheet
                width: parent.width
                wrapMode: Text.Wrap
                textFormat: Text.PlainText
                text: sheet.tr("If you expect to find \"%1\" in this location, go ahead and connect. Otherwise, it may be a different network with the same name.").arg(root.sign?.name ?? "")
            }
            Label {
                page: sheet
                width: parent.width
                wrapMode: Text.Wrap
                soft: true
                text: root.sign?.certificateText(root.sign.certificate?.problem ?? "") ?? ""
            }
            Label {
                page: sheet
                width: parent.width
                wrapMode: Text.WrapAnywhere
                textFormat: Text.PlainText
                text: [[sheet.tr("Server:"), root.sign?.certificate?.server], [sheet.tr("Issued by:"), root.sign?.certificate?.issuer], [sheet.tr("Fingerprint (SHA-256):"), root.sign?.certificate?.sha256]].filter(f => f[1]).map(f => f.join(" ")).join("\n")
            }
            PushButton {
                page: sheet
                visible: root.sign?.certificate?.problem === "name"
                text: sheet.tr("This name is right")
                onClicked: {
                    domain.text = root.sign.certificate.server;
                    root.send("");
                }
            }
            PushButton {
                page: sheet
                visible: root.sign?.certificate?.problem === "domain"
                text: sheet.tr("Enter the domain")
                onClicked: {
                    root.sign.kind = "";
                    more.open = true;
                }
            }
            PushButton {
                page: sheet
                visible: !["name", "domain"].includes(root.sign?.certificate?.problem)
                text: sheet.tr("Select the certificate...")
                onClicked: root.sign.pickFile("certificate", path => {
                    ca.path = path;
                    root.send("");
                })
            }
        }

        // ---- The form ----
        Column {
            width: parent.width
            visible: !root.asksTrust
            enabled: !root.sign?.busy
            spacing: 14

            Label {
                page: sheet
                width: parent.width
                soft: true
                wrapMode: Text.Wrap
                textFormat: Text.PlainText
                text: root.sign?.worked ? root.sign.workedText(root.sign.worked) : root.cat ? sheet.tr("Settings from %1").arg(root.cat.name || sheet.tr("the file")) + (root.cat.help ? `\n${sheet.tr("Help:")} ${root.cat.help}` : "") : sheet.tr("Enter your user name and password")
            }
            ErrorLabel {
                page: sheet
                width: parent.width
                text: root.sign?.errorText ?? ""
            }
            PushButton {
                page: sheet
                visible: Boolean(root.sign?.failedUuid) && !root.sign.busy
                text: sheet.tr("Try with compatibility")
                onClicked: root.sign.repair()
            }
            Field {
                id: user

                page: sheet
                width: parent.width
                visible: !(root.byCertificate && root.cat)
                label: sheet.tr("User name")
                hint: root.cat?.suffix ? `name@${root.cat.suffix.replace(/^@/, "")}` : ""
                onAccepted: word.input.forceActiveFocus()
                Component.onCompleted: input.forceActiveFocus()
            }
            Field {
                id: word

                page: sheet
                width: parent.width
                visible: !root.byCertificate && root.cat?.needsPassword !== false
                secret: true
                label: sheet.tr("Password")
                onAccepted: root.send("")
            }
            Row {
                id: key

                property string path: ""

                visible: root.byCertificate && !root.cat
                spacing: 12

                PushButton {
                    page: sheet
                    text: sheet.tr("Select your certificate...")
                    onClicked: root.sign.pickFile("key", path => key.path = path)
                }
                Label {
                    page: sheet
                    anchors.verticalCenter: parent.verticalCenter
                    width: 220
                    soft: true
                    text: key.path.split("/").pop()
                    textFormat: Text.PlainText
                }
            }
            Field {
                id: keyWord

                page: sheet
                width: parent.width
                visible: root.byCertificate && root.cat?.needsKeyPassword !== false
                secret: true
                label: sheet.tr("Password of the certificate")
                onAccepted: root.send("")
            }
            Item {
                id: automatic

                property bool on: true

                width: parent.width
                height: 32
                visible: !root.sign?.card

                Label {
                    page: sheet
                    anchors.verticalCenter: parent.verticalCenter
                    text: sheet.tr("Connect automatically")
                }
                RowSwitch {
                    anchors.rightMargin: 0
                    page: sheet
                    on: automatic.on
                    onMoved: v => automatic.on = v
                }
            }
            Link {
                id: more

                property bool open: false

                page: sheet
                text: more.open ? sheet.tr("Fewer options") : sheet.tr("More options")
                onClicked: more.open = !more.open
            }

            Column {
                width: parent.width
                visible: more.open
                spacing: 14

                Row {
                    spacing: 8

                    PushButton {
                        page: sheet
                        text: sheet.tr("Use the file of your school (eduroam)...")
                        onClicked: root.sign.pickFile("school", path => root.sign.useCat(path))
                    }
                    PushButton {
                        page: sheet
                        visible: root.cat !== null
                        text: sheet.tr("Remove")
                        onClicked: root.sign.cat = null
                    }
                }
                Field {
                    id: domain

                    page: sheet
                    width: parent.width
                    visible: !(root.cat?.domains?.length > 0)
                    label: sheet.tr("Domain of the server")
                    hint: user.text.includes("@") ? user.text.split("@").pop() : "school.edu"
                }
                Column {
                    width: parent.width
                    visible: root.cat === null
                    spacing: 14

                    Label {
                        page: sheet
                        text: sheet.tr("Authentication")
                    }
                    Row {
                        id: ways

                        property string value: ""

                        spacing: 8

                        Repeater {
                            model: [["", sheet.tr("Automatic")], ["peap", "PEAP"], ["ttls", "TTLS"], ["tls", sheet.tr("Certificate")]]

                            PushButton {
                                required property var modelData

                                page: sheet
                                implicitWidth: 100
                                primary: ways.value === modelData[0]
                                text: modelData[1]
                                onClicked: {
                                    ways.value = modelData[0];
                                    inner.value = "mschapv2";
                                }
                            }
                        }
                    }
                    Row {
                        id: inner

                        property string value: "mschapv2"

                        visible: ways.value === "ttls"
                        spacing: 8

                        Repeater {
                            model: [["mschapv2", "MSCHAPv2"], ["pap", "PAP"]]

                            PushButton {
                                required property var modelData

                                page: sheet
                                primary: inner.value === modelData[0]
                                text: modelData[1]
                                onClicked: inner.value = modelData[0]
                            }
                        }
                    }
                    Field {
                        id: anonymous

                        page: sheet
                        width: parent.width
                        visible: !root.byCertificate
                        label: sheet.tr("Anonymous identity (seen by everybody)")
                        hint: "anonymous@school.edu"
                    }
                    Label {
                        page: sheet
                        text: sheet.tr("Certificate of the network")
                    }
                    Row {
                        id: ca

                        property string path: ""

                        spacing: 8

                        PushButton {
                            page: sheet
                            primary: ca.path === ""
                            text: sheet.tr("Known to this computer")
                            onClicked: ca.path = ""
                        }
                        PushButton {
                            page: sheet
                            primary: ca.path !== ""
                            width: Math.min(220, implicitWidth)
                            text: ca.path === "" ? sheet.tr("From a file...") : ca.path.split("/").pop()
                            onClicked: root.sign.pickFile("certificate", path => ca.path = path)
                        }
                    }
                }
            }
        }
    }

    // The two buttons on their strip, as in every dialog of Windows
    Rectangle {
        anchors.bottom: parent.bottom
        width: parent.width
        height: 80
        color: root.kit?.dark === false ? "#eeeeee" : "#1a1a1a"

        Label {
            page: sheet
            x: 24
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - 280
            wrapMode: Text.Wrap
            soft: true
            visible: Boolean(root.sign?.busy)
            text: root.sign?.busyText ?? ""
        }
        Row {
            anchors.right: parent.right
            anchors.rightMargin: 24
            anchors.verticalCenter: parent.verticalCenter
            spacing: 8

            PushButton {
                page: sheet
                visible: !root.sign?.busy && !root.sign?.worked
                primary: !root.asksTrust
                enabled: root.good
                text: root.asksTrust ? sheet.tr("Connect without a check") : sheet.tr("Connect")
                onClicked: root.send(root.asksTrust ? "none" : "")
            }
            PushButton {
                page: sheet
                primary: root.asksTrust
                text: root.sign?.worked ? sheet.tr("Close") : sheet.tr("Cancel")
                onClicked: root.sign.close()
            }
        }
    }
}
