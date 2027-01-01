// SPDX-License-Identifier: GPL-3.0-or-later
// From: NetworkSignIn.qml of windows and nothing and the form of Caelestia that stood here; the rows draw themselves in each style
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import qs.modules.nexus.common
import qs.pieces
import qs.services

// Inside of the sign-in window
Item {
    id: root

    readonly property bool asksForm: !form.asksTrust && !NetworkSignIn.worked

    Component.onCompleted: Qt.callLater(userField.takeKeys)
    implicitHeight: body.implicitHeight + Tokens.padding.extraLarge * 2

    SignInForm {
        id: form

        sign: NetworkSignIn
        user: userField.text
        password: wordField.text
        keyPassword: keyWordField.text
        domain: domainField.text
        anonymous: anonymousField.text
        onNamed: server => domainField.write(server)
    }

    ColumnLayout {
        id: body

        x: Tokens.padding.extraLarge
        y: Tokens.padding.extraLarge
        width: parent.width - x * 2
        spacing: Tokens.spacing.small

        SectionHeader {
            first: true
            text: form.asksTrust ? Tr.tr("Is this the real network?") : NetworkSignIn.name
        }

        NoteText {
            visible: form.asksTrust
            text: Tr.tr("If you expect to find \"%1\" in this location, go ahead and connect. Otherwise, it may be a different network with the same name.").arg(NetworkSignIn.name)
        }

        NoteText {
            text: {
                if (NetworkSignIn.busy)
                    return NetworkSignIn.busyText;
                if (NetworkSignIn.worked)
                    return NetworkSignIn.workedText(NetworkSignIn.worked);
                if (form.asksTrust)
                    return NetworkSignIn.certificateText(form.certificate?.problem ?? "");
                return form.cat ? [form.cat.name, form.cat.help].filter(Boolean).join("\n") : Tr.tr("Enter your user name and password");
            }
        }

        NoteText {
            visible: form.asksTrust
            wrapMode: Text.WrapAnywhere
            text: [[Tr.tr("Server:"), form.certificate?.server], [Tr.tr("Issued by:"), form.certificate?.issuer], [Tr.tr("Fingerprint (SHA-256):"), form.certificate?.sha256]].filter(f => f[1]).map(f => f.join(" ")).join("\n")
        }

        NoteText {
            bad: true
            text: NetworkSignIn.errorText
        }

        GroupRows {
            Layout.fillWidth: true

            RowButton {
                visible: form.asksTrust
                text: ({ name: Tr.tr("This name is right"), domain: Tr.tr("Enter the domain") })[form.certificate?.problem] ?? Tr.tr("Select the certificate...")
                onClicked: {
                    const wantsDomain = form.certificate?.problem === "domain";
                    form.settle();
                    if (wantsDomain)
                        domainField.takeKeys();
                }
            }

            RowButton {
                visible: NetworkSignIn.failedUuid !== "" && !NetworkSignIn.busy
                text: Tr.tr("Try with compatibility")
                onClicked: NetworkSignIn.repair()
            }
        }

        GroupRows {
            Layout.fillWidth: true
            visible: root.asksForm
            enabled: !NetworkSignIn.busy

            TextFieldRow {
                id: userField

                visible: form.asks.user
                label: Tr.tr("User name")
                placeholderText: form.userHint
                onAccepted: wordField.takeKeys()
            }

            TextFieldRow {
                id: wordField

                visible: form.asks.password
                label: Tr.tr("Password")
                secret: true
                onAccepted: form.send()
            }

            RowButton {
                visible: form.asks.key
                text: Tr.tr("Select your certificate...")
                subtext: form.fileName(form.key)
                onClicked: NetworkSignIn.pickFile("key", path => form.key = path)
            }

            TextFieldRow {
                id: keyWordField

                visible: form.asks.keyPassword
                label: Tr.tr("Password of the certificate")
                secret: true
                onAccepted: form.send()
            }

            ToggleRow {
                visible: !NetworkSignIn.card
                text: Tr.tr("Connect automatically")
                checked: form.automatic
                onToggled: form.automatic = checked
            }

            RowButton {
                text: form.more ? Tr.tr("Fewer options") : Tr.tr("More options")
                trailingIcon: form.more ? "expand_less" : "expand_more"
                onClicked: form.more = !form.more
            }
        }

        GroupRows {
            Layout.fillWidth: true
            visible: root.asksForm && form.more
            enabled: !NetworkSignIn.busy

            RowButton {
                text: form.cat ? Tr.tr("Remove the file of your school") : Tr.tr("Use the file of your school (eduroam)...")
                subtext: form.cat ? form.fileName(form.cat.path) : ""
                onClicked: {
                    if (form.cat)
                        NetworkSignIn.cat = null;
                    else
                        NetworkSignIn.pickFile("school", path => NetworkSignIn.useCat(path));
                }
            }

            TextFieldRow {
                id: domainField

                visible: form.asks.domain
                label: Tr.tr("Domain of the server")
                placeholderText: form.domainHint
            }

            TextFieldRow {
                id: anonymousField

                visible: form.asks.anonymous
                label: Tr.tr("Anonymous identity (seen by everybody)")
                placeholderText: "anonymous@school.edu"
            }

            RowButton {
                visible: form.asks.method
                text: Tr.tr("Certificate of the network")
                subtext: form.ca === "" ? Tr.tr("Known to this computer") : form.fileName(form.ca)
                onClicked: NetworkSignIn.pickFile("certificate", path => form.ca = path)
            }

            RowButton {
                visible: form.asks.method && form.ca !== ""
                text: Tr.tr("Known to this computer")
                onClicked: form.ca = ""
            }

            ChoiceRow {
                visible: form.asks.method
                menuOnTop: true
                label: Tr.tr("Authentication")
                choices: [["", Tr.tr("Automatic")], ["peap", "PEAP"], ["ttls mschapv2", "TTLS, MSCHAPv2"], ["ttls pap", "TTLS, PAP"], ["tls", Tr.tr("Certificate")]].map(c => ({ value: c[0], text: c[1] }))
                value: form.method === "ttls" ? `ttls ${form.inner}` : form.method
                onPicked: value => form.choose(...value.split(" "))
            }
        }

        InfoRow {
            first: true
            last: true
            actions: [
                { text: NetworkSignIn.worked ? Tr.tr("Close") : Tr.tr("Cancel"), main: form.asksTrust, run: () => NetworkSignIn.close() },
                ...(NetworkSignIn.busy || NetworkSignIn.worked ? [] : [{ text: form.asksTrust ? Tr.tr("Connect without a check") : Tr.tr("Connect"), main: !form.asksTrust, off: !form.good, run: () => form.asksTrust ? form.sendUnchecked() : form.send() }])
            ]
        }
    }
}
