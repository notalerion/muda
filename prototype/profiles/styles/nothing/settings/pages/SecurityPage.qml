// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

// Mode, computer, tunnels, apps, vault, check: all on one page, as the other pages of this style
Column {
    id: root

    property var kit: null
    property var nState: null
    property var sys: null
    property var services: null

    readonly property var security: root.services?.security ?? null
    readonly property bool installed: Boolean(root.security?.installed)
    readonly property bool still: Boolean(root.security?.busy)
    // What the next press does for good
    property string sure: ""

    spacing: 18

    function openVault(verb: string): void {
        if (password.text === "")
            return;
        root.security.setVault(verb, password.text);
        password.text = again.text = "";
    }

    function tr(text: string): string {
        return root.kit ? root.kit.tr(text) : text;
    }

    // Two presses for what cannot be undone
    function twice(id: string, text: string, run: var): var {
        return root.sure !== id ? [{ text, run: () => root.sure = id }] : [
            { text: root.tr("Cancel"), run: () => root.sure = "" },
            {
                text,
                bad: true,
                run: () => {
                    root.sure = "";
                    run();
                }
            }
        ];
    }

    Component.onCompleted: root.security?.refresh()

    Line {
        kit: root.kit
        visible: sub !== ""
        bad: true
        title: root.tr("That did not work")
        sub: root.security?.error ?? ""
        actions: root.services?.session?.needsRootCopy(sub) ? [{ text: root.tr("Set up"), run: () => root.services.session.rootCopy() }] : []
    }
    Line {
        kit: root.kit
        visible: Boolean(root.security?.ready) && (!root.installed || root.security.outdated)
        icon: "lock"
        title: root.security?.outdated ? root.tr("Update the system part") : root.tr("Set up the system part")
        sub: root.tr("Needed for firewall and tunnels. Asks for your password; nothing is switched on by it")
        actions: [{ text: root.tr("Set up"), off: root.still, run: () => root.security.install() }]
    }
    Line {
        kit: root.kit
        visible: (root.security?.left ?? 0) > 0
        title: root.tr("Does the internet still work?")
        sub: root.tr("Without an answer the change is undone in %1 seconds.").arg(root.security?.left ?? 0)
        actions: [{ text: root.tr("Undo"), run: () => root.security.back() }, { text: root.tr("Keep"), run: () => root.security.keep() }]
    }

    Group {
        kit: root.kit
        title: root.tr("Mode")

        Repeater {
            model: root.security?.modes ?? []

            Line {
                required property var modelData

                kit: root.kit
                clickable: !root.still
                lit: modelData.name === root.security.mode
                title: modelData.title
                sub: modelData.sub
                value: lit ? root.tr("On") : ""
                onClicked: root.security.setMode(modelData.name)
            }
        }
        Words {
            kit: root.kit
            bad: Boolean(root.security?.trouble)
            text: root.security?.sentence ?? ""
        }
    }

    Group {
        kit: root.kit
        title: root.tr("This network")

        Toggle {
            kit: root.kit
            enabled: root.installed && root.security.state.network !== ""
            title: root.security?.state.network ? root.tr("%1 is a home network").arg(root.security.state.network) : root.tr("This is a home network")
            sub: root.security?.state.network ? root.tr("Your phone and your other computers may reach this one here") : root.tr("There is no network now")
            on: Boolean(root.security?.state.home)
            onMoved: v => root.security.trust(v)
        }
        Toggle {
            kit: root.kit
            enabled: root.installed
            title: root.tr("Go to Private in other networks")
            sub: root.tr("By itself from Normal. Going back is up to you")
            on: Boolean(root.security?.state.auto)
            onMoved: v => root.security.setOption("auto", v)
        }
        Line {
            kit: root.kit
            title: root.tr("Sign-in page of a hotel")
            sub: root.tr("One throwaway browser goes out directly for 5 minutes, the rest stays closed")
            actions: [{ text: root.tr("Open"), off: !root.installed, run: () => root.security.signIn(5) }]
        }
    }

    Group {
        kit: root.kit
        title: root.tr("This computer")

        Repeater {
            model: root.security?.switches ?? []

            Toggle {
                required property var modelData

                kit: root.kit
                enabled: root.installed && !root.still
                title: modelData.title
                sub: modelData.sub
                on: modelData.on
                onMoved: v => root.security.setSystem(modelData.key, v)
            }
        }
        Choice {
            kit: root.kit
            enabled: root.installed
            title: root.tr("Encrypted names (DNS)")
            sub: root.tr("Hides from the network which sites you look up")
            choices: root.security?.dnsChoices ?? []
            value: root.security?.dns
            onPicked: v => root.security.setSystem("dns", v)
        }
    }

    Group {
        kit: root.kit
        title: root.tr("Tunnels")

        Words {
            kit: root.kit
            text: root.tr("An app in a tunnel has no other way out: when the tunnel is down, the app has no internet.")
        }
        Repeater {
            model: root.security?.tunnels ?? []

            Line {
                required property var modelData

                kit: root.kit
                icon: "key"
                title: modelData.name
                sub: root.security.wayOfTunnel(modelData)
                actions: root.twice(`tunnel ${modelData.name}`, root.tr("Remove"), () => root.security.removeTunnel(modelData.name))
            }
        }
        Entry {
            id: tunnelName

            kit: root.kit
            enabled: root.installed
            title: root.tr("Name of a new one")
            hint: "sweden"
        }
        Line {
            kit: root.kit
            title: root.tr("The file of your provider")
            sub: root.tr("WireGuard, .conf. Mullvad and Proton VPN give it on their site; every file is for one tunnel only")
            actions: [{ text: root.tr("Choose"), off: !root.installed || tunnelName.text === "" || root.still, run: () => root.security.pickTunnel(tunnelName.text) }]
        }
        Line {
            kit: root.kit
            title: root.tr("Free one without an account")
            sub: root.security?.tools.wgcf ? root.tr("Cloudflare WARP. By this you accept its terms; Cloudflare sees your address") : root.tr("Cloudflare WARP; needs wgcf, which is not installed")
            actions: [{ text: root.tr("Get"), off: !root.installed || !root.security.tools.wgcf || root.still, run: () => root.security.freeTunnel() }]
        }
        Choice {
            kit: root.kit
            visible: root.security?.usable.length > 0
            title: root.tr("The usual tunnel")
            choices: root.security?.tunnelChoices ?? []
            value: root.security?.tunnel
            onPicked: v => root.security.setOption("tunnel", v)
        }
        Choice {
            kit: root.kit
            enabled: root.installed
            title: root.tr("The whole computer through")
            sub: root.tr("Then nothing leaves any other way, not even printers of your network")
            choices: root.security?.everythingChoices ?? []
            value: root.security?.everything
            onPicked: v => root.security.setSystem("everything", v)
        }
        Choice {
            kit: root.kit
            visible: root.security?.tunnels.length > 1
            title: root.tr("One more tunnel around all")
            sub: root.tr("Then the inner one does not see your address. Slower")
            choices: root.security?.outerChoices ?? []
            value: root.security?.system.outer || "off"
            onPicked: v => root.security.setSystem("outer", v)
        }
    }

    Group {
        kit: root.kit
        title: root.tr("Apps")

        Words {
            kit: root.kit
            text: root.tr("Opened from here an app goes its way. Opened as usual it goes out directly.")
        }
        Repeater {
            model: root.security?.apps ?? []

            Column {
                id: app

                required property var modelData
                readonly property bool open: root.sure === `app ${app.modelData.id}`

                width: parent?.width ?? 0
                z: app.open ? 10 : 0

                Line {
                    kit: root.kit
                    icon: ({ browser: "globe", files: "download" })[app.modelData.kind] ?? "apps"
                    clickable: app.modelData.kind !== "web"
                    title: app.modelData.name
                    sub: root.security.wayOf(app.modelData)
                    actions: [
                        app.modelData.running ? { text: root.tr("Close"), run: () => root.security.closeApp(app.modelData.id) } : { text: root.tr("Open"), off: app.modelData.blocked || app.modelData.lacks, run: () => root.security.open(app.modelData.id) }
                    ]
                    onClicked: root.sure = app.open ? "" : `app ${app.modelData.id}`
                }
                Choice {
                    kit: root.kit
                    visible: app.open
                    title: root.tr("In Normal")
                    choices: root.security.appChoices
                    value: app.modelData.tunnel || "-"
                    otherText: app.modelData.tunnel
                    onPicked: v => root.security.setApp(app.modelData.id, "tunnel", v)
                }
                Toggle {
                    kit: root.kit
                    visible: app.open && app.modelData.isolated && app.modelData.kind === "chat"
                    title: root.tr("May use the camera")
                    on: app.modelData.camera
                    onMoved: v => root.security.setApp(app.modelData.id, "camera", v)
                }
                Line {
                    kit: root.kit
                    visible: app.open && app.modelData.own
                    title: root.tr("Take it out of the list")
                    sub: root.tr("Its folder stays")
                    actions: [{ text: root.tr("Remove"), bad: true, run: () => root.security.forgetApp(app.modelData.id) }]
                }
            }
        }
        Entry {
            id: appName

            kit: root.kit
            title: root.tr("Name of a new one")
        }
        Line {
            kit: root.kit
            title: root.tr("Add it as")
            sub: root.tr("A mail account gets a browser of its own and the tunnel mail-NAME, so that nobody connects two accounts")
            actions: [{ text: root.tr("Mail account"), off: appName.text === "", run: () => root.security.addApp("mail", appName.text) }, { text: root.tr("Browser"), off: appName.text === "", run: () => root.security.addApp("browser", appName.text) }]
        }
        Toggle {
            kit: root.kit
            title: root.tr("Show them in the launcher")
            sub: root.tr("With “(Security)” after the name")
            on: Boolean(root.security?.state.menu)
            onMoved: v => root.security.setOption("menu", v)
        }
        Toggle {
            kit: root.kit
            title: root.tr("Links open in the browser of the app they come from")
            sub: root.tr("Becomes your default browser; the one of now comes back when you switch this off")
            on: Boolean(root.security?.state.links)
            onMoved: v => root.security.setOption("links", v)
        }
        Toggle {
            kit: root.kit
            title: root.tr("Mail may go out directly in Unprotected")
            sub: root.tr("Your providers then see your own address")
            on: Boolean(root.security?.state.mailDirect)
            onMoved: v => root.security.setOption("mailDirect", v)
        }
        Entry {
            kit: root.kit
            title: root.tr("Black for the others while you share the screen")
            hint: root.tr("Classes of windows, with commas between")
            text: (root.security?.sharing ?? []).join(", ")
            onAccepted: root.security.setOption("sharing", text.split(",").map(x => x.trim()).filter(Boolean))
        }
    }

    Group {
        kit: root.kit
        title: root.tr("Files")

        Line {
            kit: root.kit
            title: root.tr("Copy a file without hidden data")
            sub: root.security?.tools.mat2 ? root.tr("Place, names, camera. The file itself stays as it is") : root.tr("Needs mat2, which is not installed")
            actions: [{ text: root.tr("Choose"), off: !root.security?.tools.mat2, run: () => root.security.pickClean() }]
        }
        Entry {
            id: password

            kit: root.kit
            visible: Boolean(root.security?.tools.gocryptfs) && root.security.vault !== "open"
            secret: true
            title: root.security?.vault === "none" ? root.tr("New vault: a password for it") : root.tr("Open the vault")
            onAccepted: root.security.vault === "none" ? again.input.forceActiveFocus() : root.openVault("open")
        }
        Entry {
            id: again

            kit: root.kit
            visible: password.visible && root.security.vault === "none"
            secret: true
            wrong: text !== "" && text !== password.text
            title: root.tr("Once more")
            note: wrong ? root.tr("They are not the same") : ""
            noteBad: true
            onAccepted: {
                if (text === password.text)
                    root.openVault("create");
            }
        }
        Words {
            kit: root.kit
            text: root.security?.tools.gocryptfs ? root.tr("An encrypted folder, Vault. It closes when you lock the screen or after 15 minutes. Without the password it cannot be opened by anybody") : ""
        }
        Line {
            kit: root.kit
            visible: root.security?.vault === "open"
            icon: "lock"
            title: root.tr("Vault")
            sub: root.tr("It is open in your home folder")
            actions: [{ text: root.tr("Close"), run: () => root.security.setVault("close", "") }]
        }
        Line {
            kit: root.kit
            title: root.security?.panicked ? root.tr("Bring the network back") : root.tr("Close everything now")
            sub: root.tr("Network off; private apps, vault and clipboard closed")
            actions: root.security?.panicked ? [{ text: root.tr("Bring back"), run: () => root.security.panic() }] : root.twice("panic", root.tr("Close"), () => root.security.panic())
        }
    }

    Group {
        kit: root.kit
        title: root.tr("Check this computer")

        Repeater {
            model: root.security?.checks ?? []

            Line {
                required property var modelData
                readonly property var words: root.security.checkText(modelData)

                kit: root.kit
                bad: modelData.good === false
                title: words.title
                sub: words.sub
            }
        }
        Line {
            kit: root.kit
            title: root.tr("What is open")
            sub: root.tr("Firewall, programs that wait for others, encryption")
            actions: [{ text: root.tr("Check"), off: root.still, run: () => root.security.check() }]
        }
        Line {
            kit: root.kit
            title: root.security?.leak?.verdict ? root.security.verdict(root.security.leak) : root.tr("Does the tunnel leak?")
            sub: root.security?.leak?.verdict ? `${root.security.leak.direct.ip || "?"} → ${root.security.leak.inside.ip || "?"} ${root.security.leak.inside.country}` : root.tr("Asks two public addresses, am.i.mullvad.net and whoami.akamai.net, directly and through the tunnel")
            actions: [{ text: root.tr("Test"), off: !root.installed || root.security.tunnel === "" || root.still, run: () => root.security.testLeak("") }]
        }
    }

    Group {
        kit: root.kit
        title: root.tr("What this does not do")

        Repeater {
            model: root.security?.limits ?? []

            Words {
                required property string modelData

                kit: root.kit
                text: modelData
            }
        }
        Line {
            kit: root.kit
            visible: root.installed
            title: root.tr("Remove the system part")
            sub: root.tr("Everything goes back to how it was. Your tunnels stay")
            actions: root.twice("off", root.tr("Remove"), () => root.security.uninstall())
        }
    }
}
