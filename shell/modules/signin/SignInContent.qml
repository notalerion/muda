// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import Caelestia.Scheme
import qs.components
import qs.components.controls
import qs.services

// Inside of the sign-in window in Caelestia's own look
Item {
    id: root

    readonly property bool asksTrust: NetworkSignIn.kind === "certificate"
    readonly property var cat: NetworkSignIn.cat
    readonly property var certificate: NetworkSignIn.certificate
    readonly property string method: root.cat?.method ?? root.chosen
    readonly property bool byCertificate: root.method === "tls"
    readonly property bool good: root.byCertificate ? root.cat !== null && (!root.cat.needsKeyPassword || keyWord.text !== "") || root.keyPath !== "" && user.text !== "" : (user.text !== "" || Boolean(root.cat?.user)) && (word.text !== "" || root.cat?.needsPassword === false)
    property string chosen: ""
    property string inner: "mschapv2"
    property string caPath: ""
    property string keyPath: ""
    property bool more: false

    implicitHeight: body.implicitHeight + Tokens.padding.extraLarge * 2

    function fileName(path: string): string {
        return path.split("/").pop();
    }

    function send(trust: string): void {
        if (!root.good || NetworkSignIn.busy)
            return;
        NetworkSignIn.submit({
            user: user.text.trim(),
            password: word.text,
            method: root.chosen,
            inner: root.inner,
            anonymous: anonymous.text.trim(),
            domain: domain.text.trim(),
            trust: trust || (root.caPath !== "" ? "file" : ""),
            ca: root.caPath,
            key: root.keyPath,
            keyPassword: keyWord.text,
            autoconnect: true
        });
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
            text: root.asksTrust ? Tr.tr("Is this the real network?") : NetworkSignIn.name
            color: Colours.palette.onSurface
            font: Tokens.font.body.large
        }

        Words {
            text: {
                if (NetworkSignIn.busy)
                    return NetworkSignIn.busyText;
                if (NetworkSignIn.worked)
                    return NetworkSignIn.workedText(NetworkSignIn.worked);
                if (root.asksTrust)
                    return NetworkSignIn.certificateText(root.certificate?.problem ?? "");
                return root.cat ? [root.cat.name, root.cat.help].filter(t => t).join("\n") : Tr.tr("Enter your user name and password");
            }
        }
        Words {
            visible: root.asksTrust
            text: [[Tr.tr("Server:"), root.certificate?.server], [Tr.tr("Issued by:"), root.certificate?.issuer], [Tr.tr("Fingerprint (SHA-256):"), root.certificate?.sha256]].filter(f => f[1]).map(f => f.join(" ")).join("\n")
            wrapMode: Text.WrapAnywhere
        }
        TextButton {
            visible: root.asksTrust
            type: TextButton.Tonal
            text: root.certificate?.problem === "domain" ? Tr.tr("Enter the domain") : root.certificate?.problem === "name" ? Tr.tr("This name is right") : Tr.tr("Select the certificate...")
            onClicked: {
                if (root.certificate.problem === "domain") {
                    NetworkSignIn.kind = "";
                    root.more = true;
                    domain.forceActiveFocus();
                } else if (root.certificate.problem === "name") {
                    domain.text = root.certificate.server;
                    root.send("");
                } else {
                    NetworkSignIn.pickFile("certificate", path => {
                        root.caPath = path;
                        root.send("");
                    });
                }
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
            visible: !root.asksTrust && !NetworkSignIn.worked
            enabled: !NetworkSignIn.busy
            spacing: Tokens.spacing.large

            StyledTextField {
                id: user

                Layout.fillWidth: true
                visible: !(root.byCertificate && root.cat)
                placeholderText: Tr.tr("User name")
                leadingIcon: "person"
                inputMethodHints: Qt.ImhNoAutoUppercase | Qt.ImhNoPredictiveText
                onAccepted: word.forceActiveFocus()
                Component.onCompleted: forceActiveFocus()
            }
            StyledTextField {
                id: word

                Layout.fillWidth: true
                visible: !root.byCertificate && root.cat?.needsPassword !== false
                placeholderText: Tr.tr("Password")
                leadingIcon: "key"
                echoMode: TextInput.Password
                inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText
                onAccepted: root.send("")
            }
            TextButton {
                visible: root.byCertificate && !root.cat
                type: TextButton.Tonal
                text: root.keyPath === "" ? Tr.tr("Select your certificate...") : root.fileName(root.keyPath)
                onClicked: NetworkSignIn.pickFile("key", path => root.keyPath = path)
            }
            StyledTextField {
                id: keyWord

                Layout.fillWidth: true
                visible: root.byCertificate && root.cat?.needsKeyPassword !== false
                placeholderText: Tr.tr("Password of the certificate")
                leadingIcon: "key"
                echoMode: TextInput.Password
                inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText
                onAccepted: root.send("")
            }
            TextButton {
                type: TextButton.Text
                text: root.more ? Tr.tr("Fewer options") : Tr.tr("More options")
                onClicked: root.more = !root.more
            }

            ColumnLayout {
                Layout.fillWidth: true
                visible: root.more
                spacing: Tokens.spacing.large

                TextButton {
                    type: TextButton.Tonal
                    text: root.cat ? Tr.tr("Remove the file of your school") : Tr.tr("Use the file of your school (eduroam)...")
                    onClicked: {
                        if (root.cat)
                            NetworkSignIn.cat = null;
                        else
                            NetworkSignIn.pickFile("school", path => NetworkSignIn.useCat(path));
                    }
                }
                Choices {
                    visible: !root.cat
                    model: [["", Tr.tr("Automatic")], ["peap", "PEAP"], ["ttls", "TTLS"], ["tls", Tr.tr("Certificate")]]
                    value: root.chosen
                    onPicked: v => {
                        root.chosen = v;
                        root.inner = "mschapv2";
                    }
                }
                Choices {
                    visible: !root.cat && root.chosen === "ttls"
                    model: [["mschapv2", "MSCHAPv2"], ["pap", "PAP"]]
                    value: root.inner
                    onPicked: v => root.inner = v
                }
                StyledTextField {
                    id: anonymous

                    Layout.fillWidth: true
                    visible: !root.cat && !root.byCertificate
                    placeholderText: Tr.tr("Anonymous identity (seen by everybody)")
                    leadingIcon: "visibility_off"
                    inputMethodHints: Qt.ImhNoAutoUppercase | Qt.ImhNoPredictiveText
                }
                StyledTextField {
                    id: domain

                    Layout.fillWidth: true
                    visible: !root.cat
                    placeholderText: Tr.tr("Domain of the server")
                    leadingIcon: "dns"
                    inputMethodHints: Qt.ImhNoAutoUppercase | Qt.ImhNoPredictiveText
                }
                Choices {
                    visible: !root.cat
                    model: [["", Tr.tr("Known to this computer")], ["file", root.caPath === "" ? Tr.tr("From a file...") : root.fileName(root.caPath)]]
                    value: root.caPath === "" ? "" : "file"
                    onPicked: v => {
                        if (v === "")
                            root.caPath = "";
                        else
                            NetworkSignIn.pickFile("certificate", path => root.caPath = path);
                    }
                }
            }
        }

        RowLayout {
            Layout.alignment: Qt.AlignRight
            spacing: Tokens.spacing.small

            TextButton {
                type: root.asksTrust ? TextButton.Filled : TextButton.Text
                text: NetworkSignIn.worked ? Tr.tr("Close") : Tr.tr("Cancel")
                onClicked: NetworkSignIn.close()
            }
            TextButton {
                visible: !NetworkSignIn.busy && !NetworkSignIn.worked
                disabled: !root.good
                type: root.asksTrust ? TextButton.Text : TextButton.Filled
                text: root.asksTrust ? Tr.tr("Connect without a check") : Tr.tr("Connect")
                onClicked: root.send(root.asksTrust ? "none" : "")
            }
        }
    }
}
