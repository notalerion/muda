// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import qs.pieces

// Inside of the sign-in window; sign: services/NetworkSignIn.qml of the shell
Item {
    id: root

    property var kit: null
    property var services: null
    property var sign: null

    implicitHeight: body.implicitHeight + 36

    function tr(text: string): string {
        return root.kit ? root.kit.tr(text) : text;
    }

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

    Column {
        id: body

        y: 18
        width: parent.width
        spacing: 12

        Group {
            kit: root.kit
            visible: form.asksTrust
            title: root.tr("Is this the real one?")

            Line {
                kit: root.kit
                icon: "lock"
                title: root.sign?.name ?? ""
                sub: root.sign?.certificateText(form.certificate?.problem ?? "") ?? ""
            }
            Repeater {
                model: [[root.tr("Server"), form.certificate?.server], [root.tr("Issued by"), form.certificate?.issuer], ["SHA-256", form.certificate?.sha256]].filter(f => f[1])

                Line {
                    required property var modelData

                    kit: root.kit
                    title: modelData[0]
                    sub: modelData[1]
                }
            }
            Line {
                kit: root.kit
                title: root.tr("Certificate")
                actions: [
                    {
                        text: ({ name: root.tr("This name is right"), domain: root.tr("Enter the domain") })[form.certificate?.problem] ?? root.tr("Select"),
                        run: () => form.settle()
                    }
                ]
            }
        }

        Group {
            kit: root.kit
            visible: !form.asksTrust
            enabled: !root.sign?.busy
            title: root.sign?.name ?? ""

            Line {
                kit: root.kit
                visible: title !== ""
                title: root.sign?.worked ? root.tr("Connected") : root.sign?.errorText ? root.tr("Not connected") : form.cat ? (form.cat.name || root.tr("File of your school")) : ""
                sub: root.sign?.worked ? root.sign.workedText(root.sign.worked) : root.sign?.errorText || (form.cat?.help ? `${root.tr("Help:")} ${form.cat.help}` : "")
                bad: Boolean(root.sign?.errorText)
                actions: root.sign?.failedUuid && !root.sign.busy ? [{ text: root.tr("Try with compatibility"), run: () => root.sign.repair() }] : []
            }
            Entry {
                id: userField

                kit: root.kit
                visible: form.asks.user
                title: root.tr("User name")
                hint: form.userHint
                onAccepted: wordField.input.forceActiveFocus()
                Component.onCompleted: input.forceActiveFocus()
            }
            Entry {
                id: wordField

                kit: root.kit
                visible: form.asks.password
                title: root.tr("Password")
                secret: true
                onAccepted: form.send()
            }
            Line {
                kit: root.kit
                visible: form.asks.key
                title: root.tr("Your certificate")
                sub: form.fileName(form.key)
                actions: [{ text: root.tr("Select"), run: () => root.sign.pickFile("key", path => form.key = path) }]
            }
            Entry {
                id: keyWordField

                kit: root.kit
                visible: form.asks.keyPassword
                title: root.tr("Its password")
                secret: true
                onAccepted: form.send()
            }
            Toggle {
                kit: root.kit
                visible: !root.sign?.card
                title: root.tr("Connect automatically")
                on: form.automatic
                onMoved: v => form.automatic = v
            }
            Toggle {
                kit: root.kit
                title: root.tr("More")
                on: form.more
                onMoved: v => form.more = v
            }
        }

        Group {
            kit: root.kit
            visible: form.more && !form.asksTrust
            enabled: !root.sign?.busy
            title: root.tr("More")

            Line {
                kit: root.kit
                title: root.tr("File of your school")
                sub: form.cat ? form.fileName(form.cat.path) : "eduroam, .eap-config"
                actions: form.cat ? [{ text: root.tr("Remove"), run: () => root.sign.cat = null }] : [{ text: root.tr("Select"), run: () => root.sign.pickFile("school", path => root.sign.useCat(path)) }]
            }
            Entry {
                id: domainField

                kit: root.kit
                visible: form.asks.domain
                title: root.tr("Server domain")
                hint: form.domainHint
            }
            Column {
                width: parent.width
                visible: form.asks.method

                Choice {
                    kit: root.kit
                    title: root.tr("Kind of sign-in")
                    value: form.method === "ttls" ? `ttls ${form.inner}` : form.method
                    choices: [["", root.tr("Automatic")], ["peap", "PEAP"], ["ttls mschapv2", "TTLS, MSCHAPv2"], ["ttls pap", "TTLS, PAP"], ["tls", root.tr("Certificate")]].map(c => ({ text: c[1], value: c[0] }))
                    onPicked: v => form.choose(...v.split(" "))
                }
                Entry {
                    id: anonymousField

                    kit: root.kit
                    visible: form.asks.anonymous
                    title: root.tr("Outer name")
                    hint: "anonymous@school.edu"
                }
                Line {
                    kit: root.kit
                    title: root.tr("Certificate of the network")
                    sub: form.ca === "" ? root.tr("Known to this computer") : form.fileName(form.ca)
                    actions: [
                        ...(form.ca === "" ? [] : [{ text: root.tr("Remove"), run: () => form.ca = "" }]),
                        { text: root.tr("Select"), run: () => root.sign.pickFile("certificate", path => form.ca = path) }
                    ]
                }
            }
        }

        Line {
            kit: root.kit
            title: root.sign?.busy ? root.tr("Connecting...") : ""
            sub: root.sign?.busy && root.sign.step ? root.sign.busyText : ""
            actions: [
                { text: root.sign?.worked ? root.tr("Close") : root.tr("Cancel"), run: () => root.sign.close() },
                ...(root.sign?.busy || root.sign?.worked ? [] : [{ text: form.asksTrust ? root.tr("Connect without a check") : root.tr("Connect"), off: !form.good, run: () => form.asksTrust ? form.sendUnchecked() : form.send() }])
            ]
        }
    }
}
