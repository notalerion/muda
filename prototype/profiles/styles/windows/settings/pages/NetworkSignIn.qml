// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import qs.pieces

// Inside of the sign-in window: user name and password, "More", and the question about the certificate.
// sign: services/NetworkSignIn.qml of the shell
Item {
    id: root

    property var kit: null
    property var services: null
    property var sign: null

    implicitHeight: body.implicitHeight + 48 + 80

    SignInForm {
        id: form

        sign: root.sign
        user: userField.text
        password: wordField.text
        keyPassword: keyWordField.text
        domain: domainField.text
        anonymous: anonymousField.text
        onNamed: server => domainField.text = server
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
            text: form.asksTrust ? sheet.tr("Continue connecting?") : root.sign?.name ?? ""
            textFormat: Text.PlainText
        }

        // ---- The certificate is not known: what it means, and three ways ----
        Column {
            width: parent.width
            visible: form.asksTrust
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
                text: root.sign?.certificateText(form.certificate?.problem ?? "") ?? ""
            }
            Label {
                page: sheet
                width: parent.width
                wrapMode: Text.WrapAnywhere
                textFormat: Text.PlainText
                text: [[sheet.tr("Server:"), form.certificate?.server], [sheet.tr("Issued by:"), form.certificate?.issuer], [sheet.tr("Fingerprint (SHA-256):"), form.certificate?.sha256]].filter(f => f[1]).map(f => f.join(" ")).join("\n")
            }
            PushButton {
                page: sheet
                text: ({ name: sheet.tr("This name is right"), domain: sheet.tr("Enter the domain") })[form.certificate?.problem] ?? sheet.tr("Select the certificate...")
                onClicked: form.settle()
            }
        }

        // ---- The form ----
        Column {
            width: parent.width
            visible: !form.asksTrust
            enabled: !root.sign?.busy
            spacing: 14

            Label {
                page: sheet
                width: parent.width
                soft: true
                wrapMode: Text.Wrap
                textFormat: Text.PlainText
                text: root.sign?.worked ? root.sign.workedText(root.sign.worked) : form.cat ? sheet.tr("Settings from %1").arg(form.cat.name || sheet.tr("the file")) + (form.cat.help ? `\n${sheet.tr("Help:")} ${form.cat.help}` : "") : sheet.tr("Enter your user name and password")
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
                id: userField

                page: sheet
                width: parent.width
                visible: form.asks.user
                label: sheet.tr("User name")
                hint: form.userHint
                onAccepted: wordField.input.forceActiveFocus()
                Component.onCompleted: input.forceActiveFocus()
            }
            Field {
                id: wordField

                page: sheet
                width: parent.width
                visible: form.asks.password
                secret: true
                label: sheet.tr("Password")
                onAccepted: form.send()
            }
            Row {
                visible: form.asks.key
                spacing: 12

                PushButton {
                    page: sheet
                    text: sheet.tr("Select your certificate...")
                    onClicked: root.sign.pickFile("key", path => form.key = path)
                }
                Label {
                    page: sheet
                    anchors.verticalCenter: parent.verticalCenter
                    width: 220
                    soft: true
                    text: form.fileName(form.key)
                    textFormat: Text.PlainText
                }
            }
            Field {
                id: keyWordField

                page: sheet
                width: parent.width
                visible: form.asks.keyPassword
                secret: true
                label: sheet.tr("Password of the certificate")
                onAccepted: form.send()
            }
            Item {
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
                    on: form.automatic
                    onMoved: v => form.automatic = v
                }
            }
            Link {
                page: sheet
                text: form.more ? sheet.tr("Fewer options") : sheet.tr("More options")
                onClicked: form.more = !form.more
            }

            Column {
                width: parent.width
                visible: form.more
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
                        visible: form.cat !== null
                        text: sheet.tr("Remove")
                        onClicked: root.sign.cat = null
                    }
                }
                Field {
                    id: domainField

                    page: sheet
                    width: parent.width
                    visible: form.asks.domain
                    label: sheet.tr("Domain of the server")
                    hint: form.domainHint
                }
                Column {
                    width: parent.width
                    visible: form.asks.method
                    spacing: 14

                    Label {
                        page: sheet
                        text: sheet.tr("Authentication")
                    }
                    Row {
                        spacing: 8

                        Repeater {
                            model: [["", sheet.tr("Automatic")], ["peap", "PEAP"], ["ttls", "TTLS"], ["tls", sheet.tr("Certificate")]]

                            PushButton {
                                required property var modelData

                                page: sheet
                                implicitWidth: 100
                                primary: form.method === modelData[0]
                                text: modelData[1]
                                onClicked: form.choose(modelData[0])
                            }
                        }
                    }
                    Row {
                        visible: form.method === "ttls"
                        spacing: 8

                        Repeater {
                            model: [["mschapv2", "MSCHAPv2"], ["pap", "PAP"]]

                            PushButton {
                                required property var modelData

                                page: sheet
                                primary: form.inner === modelData[0]
                                text: modelData[1]
                                onClicked: form.inner = modelData[0]
                            }
                        }
                    }
                    Field {
                        id: anonymousField

                        page: sheet
                        width: parent.width
                        visible: form.asks.anonymous
                        label: sheet.tr("Anonymous identity (seen by everybody)")
                        hint: "anonymous@school.edu"
                    }
                    Label {
                        page: sheet
                        text: sheet.tr("Certificate of the network")
                    }
                    Row {
                        spacing: 8

                        PushButton {
                            page: sheet
                            primary: form.ca === ""
                            text: sheet.tr("Known to this computer")
                            onClicked: form.ca = ""
                        }
                        PushButton {
                            page: sheet
                            primary: form.ca !== ""
                            width: Math.min(220, implicitWidth)
                            text: form.ca === "" ? sheet.tr("From a file...") : form.fileName(form.ca)
                            onClicked: root.sign.pickFile("certificate", path => form.ca = path)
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
        color: root.kit.dark === false ? "#eeeeee" : "#1a1a1a"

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
                primary: !form.asksTrust
                enabled: form.good
                text: form.asksTrust ? sheet.tr("Connect without a check") : sheet.tr("Connect")
                onClicked: form.asksTrust ? form.sendUnchecked() : form.send()
            }
            PushButton {
                page: sheet
                primary: form.asksTrust
                text: root.sign?.worked ? sheet.tr("Close") : sheet.tr("Cancel")
                onClicked: root.sign.close()
            }
        }
    }
}
