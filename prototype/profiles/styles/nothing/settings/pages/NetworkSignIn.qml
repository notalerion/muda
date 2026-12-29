// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

// Inside of the sign-in window; sign: services/NetworkSignIn.qml of the shell
Item {
    id: root

    property var kit: null
    property var services: null
    property var sign: null
    readonly property bool asksTrust: root.sign?.kind === "certificate"
    readonly property var cat: root.sign?.cat ?? null
    readonly property string method: root.cat?.method ?? root.chosen
    readonly property bool byCertificate: root.method === "tls"
    readonly property bool good: root.byCertificate ? root.cat !== null && (!root.cat.needsKeyPassword || keyWord.text !== "") || root.keyPath !== "" && user.text !== "" : (user.text !== "" || Boolean(root.cat?.user)) && (word.text !== "" || root.cat?.needsPassword === false)
    property string chosen: ""
    property string inner: "mschapv2"
    property string caPath: ""
    property string keyPath: ""
    property bool automatic: true
    property bool more: false

    implicitHeight: body.implicitHeight + 36

    function tr(text: string): string {
        return root.kit ? root.kit.tr(text) : text;
    }

    function fileName(path: string): string {
        return path.split("/").pop();
    }

    function send(trust: string): void {
        if (!root.good || root.sign.busy)
            return;
        root.sign.submit({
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
            autoconnect: root.automatic
        });
    }

    Column {
        id: body

        x: 18
        y: 18
        width: parent.width - 36
        spacing: 12

        Group {
            kit: root.kit
            visible: root.asksTrust
            title: root.tr("Is this the real one?")

            Line {
                kit: root.kit
                icon: "lock"
                title: root.sign?.name ?? ""
                sub: root.sign?.certificateText(root.sign.certificate?.problem ?? "") ?? ""
            }
            Repeater {
                model: [[root.tr("Server"), root.sign?.certificate?.server], [root.tr("Issued by"), root.sign?.certificate?.issuer], ["SHA-256", root.sign?.certificate?.sha256]].filter(f => f[1])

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
                    root.sign?.certificate?.problem === "domain" ? {
                        text: root.tr("Enter the domain"),
                        run: () => {
                            root.sign.kind = "";
                            root.more = true;
                        }
                    } : root.sign?.certificate?.problem === "name" ? {
                        text: root.tr("This name is right"),
                        run: () => {
                            domain.text = root.sign.certificate.server;
                            root.send("");
                        }
                    } : {
                        text: root.tr("Select"),
                        run: () => root.sign.pickFile("certificate", path => {
                            root.caPath = path;
                            root.send("");
                        })
                    }
                ]
            }
        }

        Group {
            kit: root.kit
            visible: !root.asksTrust
            enabled: !root.sign?.busy
            title: root.sign?.name ?? ""

            Line {
                kit: root.kit
                visible: title !== ""
                title: root.sign?.worked ? root.tr("Connected") : root.sign?.errorText ? root.tr("Not connected") : root.cat ? (root.cat.name || root.tr("File of your school")) : ""
                sub: root.sign?.worked ? root.sign.workedText(root.sign.worked) : root.sign?.errorText || (root.cat?.help ? `${root.tr("Help:")} ${root.cat.help}` : "")
                bad: Boolean(root.sign?.errorText)
                actions: root.sign?.failedUuid && !root.sign.busy ? [{ text: root.tr("Try with compatibility"), run: () => root.sign.repair() }] : []
            }
            Entry {
                id: user

                kit: root.kit
                visible: !(root.byCertificate && root.cat)
                title: root.tr("User name")
                hint: root.cat?.suffix ? `name@${root.cat.suffix.replace(/^@/, "")}` : ""
                onAccepted: word.input.forceActiveFocus()
                Component.onCompleted: input.forceActiveFocus()
            }
            Entry {
                id: word

                kit: root.kit
                visible: !root.byCertificate && root.cat?.needsPassword !== false
                title: root.tr("Password")
                secret: true
                onAccepted: root.send("")
            }
            Line {
                kit: root.kit
                visible: root.byCertificate && !root.cat
                title: root.tr("Your certificate")
                sub: root.fileName(root.keyPath)
                actions: [{ text: root.tr("Select"), run: () => root.sign.pickFile("key", path => root.keyPath = path) }]
            }
            Entry {
                id: keyWord

                kit: root.kit
                visible: root.byCertificate && root.cat?.needsKeyPassword !== false
                title: root.tr("Its password")
                secret: true
                onAccepted: root.send("")
            }
            Toggle {
                kit: root.kit
                visible: !root.sign?.card
                title: root.tr("Connect automatically")
                on: root.automatic
                onMoved: v => root.automatic = v
            }
            Toggle {
                kit: root.kit
                title: root.tr("More")
                on: root.more
                onMoved: v => root.more = v
            }
        }

        Group {
            kit: root.kit
            visible: root.more && !root.asksTrust
            enabled: !root.sign?.busy
            title: root.tr("More")

            Line {
                kit: root.kit
                title: root.tr("File of your school")
                sub: root.cat ? root.fileName(root.cat.path) : "eduroam, .eap-config"
                actions: root.cat ? [{ text: root.tr("Remove"), run: () => root.sign.cat = null }] : [{ text: root.tr("Select"), run: () => root.sign.pickFile("school", path => root.sign.useCat(path)) }]
            }
            Entry {
                id: domain

                kit: root.kit
                visible: !(root.cat?.domains?.length > 0)
                title: root.tr("Server domain")
                hint: user.text.includes("@") ? user.text.split("@").pop() : "school.edu"
            }
            Column {
                width: parent.width
                visible: root.cat === null

                Choice {
                    kit: root.kit
                    title: root.tr("Kind of sign-in")
                    value: root.chosen === "ttls" ? `ttls ${root.inner}` : root.chosen
                    choices: [["", root.tr("Automatic")], ["peap", "PEAP"], ["ttls mschapv2", "TTLS, MSCHAPv2"], ["ttls pap", "TTLS, PAP"], ["tls", root.tr("Certificate")]].map(c => ({ text: c[1], value: c[0] }))
                    onPicked: v => {
                        root.inner = v.split(" ")[1] ?? "mschapv2";
                        root.chosen = v.split(" ")[0];
                    }
                }
                Entry {
                    id: anonymous

                    kit: root.kit
                    visible: !root.byCertificate
                    title: root.tr("Outer name")
                    hint: "anonymous@school.edu"
                }
                Line {
                    kit: root.kit
                    title: root.tr("Certificate of the network")
                    sub: root.caPath === "" ? root.tr("Known to this computer") : root.fileName(root.caPath)
                    actions: [
                        ...(root.caPath === "" ? [] : [{ text: root.tr("Remove"), run: () => root.caPath = "" }]),
                        { text: root.tr("Select"), run: () => root.sign.pickFile("certificate", path => root.caPath = path) }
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
                ...(root.sign?.busy || root.sign?.worked ? [] : [{ text: root.asksTrust ? root.tr("Connect without a check") : root.tr("Connect"), off: !root.good, run: () => root.send(root.asksTrust ? "none" : "") }])
            ]
        }
    }
}
