// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import Caelestia.Scheme
import qs.components
import qs.components.controls
import qs.pieces
import qs.services

// Inside of the sign-in window in Caelestia's own look
Item {
    id: root

    implicitHeight: body.implicitHeight + Tokens.padding.extraLarge * 2

    SignInForm {
        id: form

        sign: NetworkSignIn
        user: userField.text
        password: wordField.text
        keyPassword: keyWordField.text
        domain: domainField.text
        anonymous: anonymousField.text
        onNamed: server => domainField.text = server
    }

    component Words: StyledText {
        Layout.fillWidth: true
        visible: text !== ""
        wrapMode: Text.Wrap
        textFormat: Text.PlainText
        color: Colours.palette.onSurfaceVariant
        font: Tokens.font.body.small
    }

    component Choices: RowLayout {
        id: choices

        property var model: []
        property string value
        signal picked(value: string)

        spacing: Tokens.spacing.small

        Repeater {
            model: choices.model

            TextButton {
                required property var modelData

                type: choices.value === modelData[0] ? TextButton.Filled : TextButton.Tonal
                text: modelData[1]
                onClicked: choices.picked(modelData[0])
            }
        }
    }

    ColumnLayout {
        id: body

        x: Tokens.padding.extraLarge
        y: Tokens.padding.extraLarge
        width: parent.width - x * 2
        spacing: Tokens.spacing.large

        Words {
            text: form.asksTrust ? Tr.tr("Is this the real network?") : NetworkSignIn.name
            color: Colours.palette.onSurface
            font: Tokens.font.body.large
        }

        Words {
            text: {
                if (NetworkSignIn.busy)
                    return NetworkSignIn.busyText;
                if (NetworkSignIn.worked)
                    return NetworkSignIn.workedText(NetworkSignIn.worked);
                if (form.asksTrust)
                    return NetworkSignIn.certificateText(form.certificate?.problem ?? "");
                return form.cat ? [form.cat.name, form.cat.help].filter(t => t).join("\n") : Tr.tr("Enter your user name and password");
            }
        }
        Words {
            visible: form.asksTrust
            text: [[Tr.tr("Server:"), form.certificate?.server], [Tr.tr("Issued by:"), form.certificate?.issuer], [Tr.tr("Fingerprint (SHA-256):"), form.certificate?.sha256]].filter(f => f[1]).map(f => f.join(" ")).join("\n")
            wrapMode: Text.WrapAnywhere
        }
        TextButton {
            visible: form.asksTrust
            type: TextButton.Tonal
            text: ({ name: Tr.tr("This name is right"), domain: Tr.tr("Enter the domain") })[form.certificate?.problem] ?? Tr.tr("Select the certificate...")
            onClicked: {
                const wantsDomain = form.certificate?.problem === "domain";
                form.settle();
                if (wantsDomain)
                    domainField.forceActiveFocus();
            }
        }

        Words {
            text: NetworkSignIn.errorText
            color: Colours.palette.error
        }
        TextButton {
            visible: NetworkSignIn.failedUuid !== "" && !NetworkSignIn.busy
            type: TextButton.Tonal
            text: Tr.tr("Try with compatibility")
            onClicked: NetworkSignIn.repair()
        }

        ColumnLayout {
            Layout.fillWidth: true
            visible: !form.asksTrust && !NetworkSignIn.worked
            enabled: !NetworkSignIn.busy
            spacing: Tokens.spacing.large

            StyledTextField {
                id: userField

                Layout.fillWidth: true
                visible: form.asks.user
                placeholderText: Tr.tr("User name")
                leadingIcon: "person"
                inputMethodHints: Qt.ImhNoAutoUppercase | Qt.ImhNoPredictiveText
                onAccepted: wordField.forceActiveFocus()
                Component.onCompleted: forceActiveFocus()
            }
            StyledTextField {
                id: wordField

                Layout.fillWidth: true
                visible: form.asks.password
                placeholderText: Tr.tr("Password")
                leadingIcon: "key"
                echoMode: TextInput.Password
                inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText
                onAccepted: form.send()
            }
            TextButton {
                visible: form.asks.key
                type: TextButton.Tonal
                text: form.key === "" ? Tr.tr("Select your certificate...") : form.fileName(form.key)
                onClicked: NetworkSignIn.pickFile("key", path => form.key = path)
            }
            StyledTextField {
                id: keyWordField

                Layout.fillWidth: true
                visible: form.asks.keyPassword
                placeholderText: Tr.tr("Password of the certificate")
                leadingIcon: "key"
                echoMode: TextInput.Password
                inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText
                onAccepted: form.send()
            }
            TextButton {
                type: TextButton.Text
                text: form.more ? Tr.tr("Fewer options") : Tr.tr("More options")
                onClicked: form.more = !form.more
            }

            ColumnLayout {
                Layout.fillWidth: true
                visible: form.more
                spacing: Tokens.spacing.large

                TextButton {
                    type: TextButton.Tonal
                    text: form.cat ? Tr.tr("Remove the file of your school") : Tr.tr("Use the file of your school (eduroam)...")
                    onClicked: {
                        if (form.cat)
                            NetworkSignIn.cat = null;
                        else
                            NetworkSignIn.pickFile("school", path => NetworkSignIn.useCat(path));
                    }
                }
                Choices {
                    visible: form.asks.method
                    model: [["", Tr.tr("Automatic")], ["peap", "PEAP"], ["ttls", "TTLS"], ["tls", Tr.tr("Certificate")]]
                    value: form.method
                    onPicked: v => form.choose(v)
                }
                Choices {
                    visible: form.asks.method && form.method === "ttls"
                    model: [["mschapv2", "MSCHAPv2"], ["pap", "PAP"]]
                    value: form.inner
                    onPicked: v => form.inner = v
                }
                StyledTextField {
                    id: anonymousField

                    Layout.fillWidth: true
                    visible: form.asks.anonymous
                    placeholderText: Tr.tr("Anonymous identity (seen by everybody)")
                    leadingIcon: "visibility_off"
                    inputMethodHints: Qt.ImhNoAutoUppercase | Qt.ImhNoPredictiveText
                }
                StyledTextField {
                    id: domainField

                    Layout.fillWidth: true
                    visible: form.asks.domain
                    placeholderText: Tr.tr("Domain of the server")
                    leadingIcon: "dns"
                    inputMethodHints: Qt.ImhNoAutoUppercase | Qt.ImhNoPredictiveText
                }
                Choices {
                    visible: form.asks.method
                    model: [["", Tr.tr("Known to this computer")], ["file", form.ca === "" ? Tr.tr("From a file...") : form.fileName(form.ca)]]
                    value: form.ca === "" ? "" : "file"
                    onPicked: v => {
                        if (v === "")
                            form.ca = "";
                        else
                            NetworkSignIn.pickFile("certificate", path => form.ca = path);
                    }
                }
            }
        }

        RowLayout {
            Layout.alignment: Qt.AlignRight
            spacing: Tokens.spacing.small

            TextButton {
                type: form.asksTrust ? TextButton.Filled : TextButton.Text
                text: NetworkSignIn.worked ? Tr.tr("Close") : Tr.tr("Cancel")
                onClicked: NetworkSignIn.close()
            }
            TextButton {
                visible: !NetworkSignIn.busy && !NetworkSignIn.worked
                disabled: !form.good
                type: form.asksTrust ? TextButton.Text : TextButton.Filled
                text: form.asksTrust ? Tr.tr("Connect without a check") : Tr.tr("Connect")
                onClicked: form.asksTrust ? form.sendUnchecked() : form.send()
            }
        }
    }
}
