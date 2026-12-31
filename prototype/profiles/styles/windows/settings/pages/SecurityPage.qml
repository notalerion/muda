// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

// Windows Security: its areas as cards of one page
Page {
    id: root

    readonly property var security: root.services?.security ?? null
    readonly property bool installed: Boolean(root.security?.installed)
    readonly property bool still: Boolean(root.security?.busy)
    readonly property bool checked: Boolean(root.security?.checks)
    property string gone: ""

    Component.onCompleted: {
        root.security?.refresh();
        root.security?.check();
    }

    Label {
        page: root
        width: root.width
        wrapMode: Text.Wrap
        soft: true
        text: root.security?.sentence ?? ""
    }
    ErrorLabel {
        page: root
        width: root.width
        text: root.security?.error ?? ""
    }
    ButtonRow {
        page: root
        visible: Boolean(root.security?.ready) && (!root.installed || root.security.outdated)
        icon: "shield"
        title: root.security?.outdated ? root.tr("Update the system part") : root.tr("Set up the system part")
        sub: root.tr("Needed for firewall and tunnels. Asks for your password; nothing is switched on by it")
        button: root.tr("Set up")
        ready: !root.still
        onPressed: root.security.install()
    }
    ButtonRow {
        page: root
        visible: (root.security?.left ?? 0) > 0
        icon: "vpn"
        title: root.tr("Does the internet still work?")
        sub: root.tr("Without an answer the change is undone in %1 seconds.").arg(root.security?.left ?? 0)
        button: root.tr("Keep")
        onPressed: root.security.keep()
    }

    Heading {
        page: root
        text: root.tr("Protection areas")
    }
    ComboRow {
        page: root
        enabled: !root.still
        icon: "shield"
        title: root.tr("Protection mode")
        sub: root.security?.current?.sub ?? root.tr("No protection has been switched on yet.")
        choices: (root.security?.modes ?? []).map(m => ({ text: m.title, value: m.name }))
        value: root.security?.mode
        otherText: root.tr("Choose")
        onPicked: v => root.security.setMode(v)
    }
    Expander {
        page: root
        icon: "network"
        title: root.tr("Firewall & network protection")
        sub: root.security?.system.firewall ? root.tr("Firewall is on") : root.tr("Firewall is off")

        Repeater {
            model: root.installed ? [
                { title: root.security.state.network ? root.tr("%1 is a home network").arg(root.security.state.network) : root.tr("This is a home network"), sub: root.security.state.network ? root.tr("Your phone and your other computers may reach this one here") : root.tr("There is no network now"), off: !root.security.state.network, on: root.security.state.home, set: v => root.security.trust(v) },
                { title: root.tr("Go to Private in other networks"), sub: root.tr("By itself from Normal. Going back is up to you"), on: root.security.state.auto, set: v => root.security.setOption("auto", v) },
                ...root.security.switches.map(s => ({ title: s.title, sub: s.sub, on: s.on, set: v => root.security.setSystem(s.key, v) }))
            ] : []

            InnerRow {
                id: net

                required property var modelData

                page: root
                enabled: !net.modelData.off
                opacity: enabled ? 1 : 0.4
                title: net.modelData.title
                sub: net.modelData.sub

                RowSwitch {
                    page: root
                    anchors.right: parent.right
                    anchors.rightMargin: 16
                    anchors.verticalCenter: parent.verticalCenter
                    on: Boolean(net.modelData.on)
                    onMoved: v => net.modelData.set(v)
                }
            }
        }
        InnerCombo {
            page: root
            enabled: root.installed
            title: root.tr("Encrypted DNS")
            choices: root.security?.dnsChoices ?? []
            value: root.security?.dns
            onPicked: v => root.security.setSystem("dns", v)
        }
    }
    Expander {
        page: root
        icon: "vpn"
        title: root.tr("VPN tunnels")
        sub: root.tr("An app in a tunnel has no other way out: when the tunnel is down, the app has no internet.")

        Repeater {
            model: root.security?.tunnels ?? []

            InnerRow {
                id: tunnel

                required property var modelData

                page: root
                title: tunnel.modelData.name
                sub: root.security.wayOfTunnel(tunnel.modelData)

                PushButton {
                    page: root
                    anchors.right: parent.right
                    anchors.rightMargin: 16
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.tr("Remove")
                    onClicked: {
                        root.gone = tunnel.modelData.name;
                        removal.open();
                    }
                }
            }
        }
        InnerCombo {
            page: root
            visible: root.security?.usable.length > 0
            title: root.tr("The usual tunnel")
            choices: root.security?.tunnelChoices ?? []
            value: root.security?.tunnel
            onPicked: v => root.security.setOption("tunnel", v)
        }
        InnerCombo {
            page: root
            enabled: root.installed
            title: root.tr("The whole computer through")
            choices: root.security?.everythingChoices ?? []
            value: root.security?.everything
            onPicked: v => root.security.setSystem("everything", v)
        }
        InnerCombo {
            page: root
            visible: root.security?.tunnels.length > 1
            title: root.tr("One more tunnel around all")
            sub: root.tr("Then the inner one does not see your address. Slower")
            choices: root.security?.outerChoices ?? []
            value: root.security?.system.outer || "off"
            onPicked: v => root.security.setSystem("outer", v)
        }
        InnerRow {
            page: root
            title: root.tr("Add a tunnel")
            sub: root.security?.tools.wgcf ? root.tr("A WireGuard file of your provider, or a free one from Cloudflare") : root.tr("A WireGuard file of your provider")

            PushButton {
                page: root
                visible: root.installed
                anchors.right: parent.right
                anchors.rightMargin: 16
                anchors.verticalCenter: parent.verticalCenter
                text: root.tr("Add")
                onClicked: adding.open()
            }
        }
    }
    Expander {
        page: root
        icon: "apps"
        title: root.tr("App & browser control")
        sub: root.tr("Opened from here an app goes its way. Opened as usual it goes out directly.")

        Repeater {
            model: root.security?.apps ?? []

            InnerRow {
                id: app

                required property var modelData

                page: root
                title: app.modelData.name
                sub: root.security.wayOf(app.modelData)

                Row {
                    anchors.right: parent.right
                    anchors.rightMargin: 16
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 8

                    PushButton {
                        page: root
                        visible: app.modelData.own && !app.modelData.running
                        text: root.tr("Remove")
                        onClicked: root.security.forgetApp(app.modelData.id)
                    }
                    PushButton {
                        page: root
                        visible: app.modelData.kind !== "web"
                        text: app.modelData.tunnel === "*" ? root.tr("The usual tunnel") : app.modelData.tunnel.replace("-", "") === "" ? root.tr("Directly") : app.modelData.tunnel
                        // The next way of the list
                        onClicked: {
                            const all = root.security.appChoices;
                            const now = all.findIndex(c => c.value === (app.modelData.tunnel || "-"));
                            root.security.setApp(app.modelData.id, "tunnel", all[(now + 1) % all.length].value);
                        }
                    }
                    PushButton {
                        page: root
                        enabled: app.modelData.running || !app.modelData.blocked && !app.modelData.lacks
                        opacity: enabled ? 1 : 0.4
                        text: app.modelData.running ? root.tr("Close") : root.tr("Open")
                        onClicked: app.modelData.running ? root.security.closeApp(app.modelData.id) : root.security.open(app.modelData.id)
                    }
                }
            }
        }
        InnerRow {
            page: root
            title: root.tr("Another browser or mail account")
            sub: root.tr("Its own sign-ins; mail also a tunnel of its own")

            PushButton {
                page: root
                anchors.right: parent.right
                anchors.rightMargin: 16
                anchors.verticalCenter: parent.verticalCenter
                text: root.tr("Add")
                onClicked: another.open()
            }
        }
        Repeater {
            model: root.security ? [
                { key: "menu", title: root.tr("Show them in Start"), sub: root.tr("With “(Security)” after the name") },
                { key: "links", title: root.tr("Links open in the browser of the app they come from"), sub: root.tr("Becomes your default browser until you switch it off") },
                { key: "mailDirect", title: root.tr("Mail may go out directly in Unprotected"), sub: root.tr("Your providers then see your own address") }
            ] : []

            InnerRow {
                id: rule

                required property var modelData

                page: root
                title: rule.modelData.title
                sub: rule.modelData.sub

                RowSwitch {
                    page: root
                    anchors.right: parent.right
                    anchors.rightMargin: 16
                    anchors.verticalCenter: parent.verticalCenter
                    on: Boolean(root.security.state[rule.modelData.key])
                    onMoved: v => root.security.setOption(rule.modelData.key, v)
                }
            }
        }
    }
    Expander {
        page: root
        icon: "monitor"
        title: root.tr("Device security")
        sub: !root.checked ? root.tr("One moment...") : root.security.checks.some(c => c.good === false) ? root.tr("Something needs your attention") : root.tr("No action needed")

        Repeater {
            model: root.security?.checks ?? []

            InnerRow {
                required property var modelData
                readonly property var words: root.security.checkText(modelData)

                page: root
                title: words.title
                sub: words.sub

                Label {
                    page: root
                    anchors.right: parent.right
                    anchors.rightMargin: 16
                    anchors.verticalCenter: parent.verticalCenter
                    soft: parent.modelData.good !== false
                    text: parent.modelData.good === false ? root.tr("Attention") : ""
                }
            }
        }
        InnerRow {
            page: root
            title: root.security?.leak?.verdict ? root.security.verdict(root.security.leak) : root.tr("Does the tunnel leak?")
            sub: root.security?.leak?.verdict ? `${root.security.leak.direct.ip || "?"} → ${root.security.leak.inside.ip || "?"} ${root.security.leak.inside.country}` : root.tr("Asks am.i.mullvad.net and whoami.akamai.net")

            PushButton {
                page: root
                visible: root.installed && root.security.tunnel !== ""
                anchors.right: parent.right
                anchors.rightMargin: 16
                anchors.verticalCenter: parent.verticalCenter
                text: root.security?.leak?.waiting ? root.tr("One moment...") : root.tr("Test")
                onClicked: root.security.testLeak("")
            }
        }
    }

    Heading {
        page: root
        text: root.tr("Tools")
    }
    ButtonRow {
        page: root
        visible: Boolean(root.security?.tools.gocryptfs)
        icon: "lock"
        title: root.tr("Vault")
        sub: root.security?.vault === "open" ? root.tr("It is open in your home folder") : root.tr("An encrypted folder that closes when you lock the screen")
        button: root.security?.vault === "open" ? root.tr("Close") : root.security?.vault === "none" ? root.tr("Create") : root.tr("Open")
        onPressed: root.security.vault === "open" ? root.security.setVault("close", "") : vault.open()
    }
    ButtonRow {
        page: root
        icon: "delete"
        title: root.tr("Copy a file without hidden data")
        sub: root.security?.tools.mat2 ? root.tr("Place, names, camera. The file itself stays as it is") : root.tr("Needs mat2, which is not installed")
        button: root.tr("Choose")
        ready: Boolean(root.security?.tools.mat2)
        onPressed: root.security.pickClean()
    }
    ButtonRow {
        page: root
        icon: "wifi"
        title: root.tr("Sign-in page of a hotel")
        sub: root.tr("One throwaway browser goes out directly for 5 minutes, the rest stays closed")
        button: root.tr("Open")
        ready: root.installed
        onPressed: root.security.signIn(5)
    }
    ButtonRow {
        page: root
        icon: "power"
        title: root.security?.panicked ? root.tr("Bring the network back") : root.tr("Close everything now")
        sub: root.tr("Network off; private apps, vault and clipboard closed")
        button: root.security?.panicked ? root.tr("Bring back") : root.tr("Close")
        onPressed: root.security.panicked ? root.security.panic() : panic.open()
    }
    ButtonRow {
        page: root
        visible: root.installed
        icon: "delete"
        title: root.tr("Remove the system part")
        sub: root.tr("Everything goes back to how it was. Your tunnels stay")
        button: root.tr("Remove")
        onPressed: off.open()
    }

    Heading {
        page: root
        text: root.tr("What this does not do")
    }
    Label {
        page: root
        width: root.width
        wrapMode: Text.Wrap
        soft: true
        text: (root.security?.limits ?? []).join("\n")
    }

    Dialog {
        id: adding

        page: root
        title: root.tr("Add a tunnel")
        accept: root.tr("Choose the file")
        ready: tunnelName.text !== ""
        onAccepted: root.security.pickTunnel(tunnelName.text)

        Field {
            id: tunnelName

            page: root
            width: parent.width
            label: root.tr("Name")
            hint: "sweden"
        }
        PushButton {
            page: root
            visible: Boolean(root.security?.tools.wgcf)
            text: root.tr("Free one: accept the terms of Cloudflare WARP")
            onClicked: {
                adding.close();
                root.security.freeTunnel();
            }
        }
    }
    Dialog {
        id: another

        page: root
        title: root.tr("Another browser or mail account")
        accept: root.tr("Mail account")
        ready: appName.text !== ""
        onAccepted: root.security.addApp("mail", appName.text)

        Field {
            id: appName

            page: root
            width: parent.width
            label: root.tr("Name")
        }
        PushButton {
            page: root
            enabled: appName.text !== ""
            opacity: enabled ? 1 : 0.4
            text: root.tr("Add it as a browser")
            onClicked: {
                another.close();
                root.security.addApp("browser", appName.text);
            }
        }
    }
    Dialog {
        id: vault

        page: root
        title: root.tr("Vault")
        accept: root.security?.vault === "none" ? root.tr("Create") : root.tr("Open")
        ready: word.text.length > 7 && (root.security?.vault !== "none" || again.text === word.text)
        onAccepted: {
            root.security.setVault(root.security.vault === "none" ? "create" : "open", word.text);
            word.text = again.text = "";
        }
        onRefused: word.text = again.text = ""
        onOpened: word.input.forceActiveFocus()

        Field {
            id: word

            page: root
            width: parent.width
            secret: true
            label: root.tr("Password")
            onAccepted: again.visible ? again.input.forceActiveFocus() : vault.agree()
        }
        Field {
            id: again

            page: root
            width: parent.width
            visible: root.security?.vault === "none"
            secret: true
            label: root.tr("Once more")
            onAccepted: vault.agree()
        }
        Label {
            page: root
            width: parent.width
            visible: again.visible && again.text !== "" && again.text !== word.text
            wrapMode: Text.Wrap
            text: root.tr("They are not the same")
        }
        Label {
            page: root
            width: parent.width
            wrapMode: Text.Wrap
            soft: true
            text: root.tr("Without the password it cannot be opened by anybody.")
        }
    }
    Dialog {
        id: removal

        page: root
        title: root.tr("Remove %1?").arg(root.gone)
        accept: root.tr("Remove")
        onAccepted: root.security.removeTunnel(root.gone)

        Label {
            page: root
            width: parent.width
            wrapMode: Text.Wrap
            text: root.tr("Apps that use it do not open any more.")
        }
    }
    Dialog {
        id: panic

        page: root
        title: root.tr("Close everything now?")
        accept: root.tr("Close")
        onAccepted: root.security.panic()

        Label {
            page: root
            width: parent.width
            wrapMode: Text.Wrap
            text: root.tr("Network off; private apps, vault and clipboard closed")
        }
    }
    Dialog {
        id: off

        page: root
        title: root.tr("Remove the system part?")
        accept: root.tr("Remove")
        onAccepted: root.security.uninstall()

        Label {
            page: root
            width: parent.width
            wrapMode: Text.Wrap
            text: root.tr("All protection goes off. Everything goes back to how it was.")
        }
    }
}
