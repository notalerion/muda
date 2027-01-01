// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import Caelestia.Scheme
import qs.components
import qs.components.controls
import qs.modules.nexus
import qs.modules.nexus.common

// Mode, this computer, and the ways to tunnels, apps, vault and check
PageBase {
    id: root

    readonly property var security: SettingsKit.services?.security ?? null
    readonly property bool installed: Boolean(root.security?.installed)

    function openVault(verb: string): void {
        if (password.text === "")
            return;
        root.security.setVault(verb, password.text);
        password.clear();
        again.clear();
    }

    readonly property bool wallOn: root.installed && Boolean(root.security.system.firewall) && root.security.net.holds === true
    readonly property string wallText: root.wallOn ? Tr.tr("Nothing gets in that was not asked for")
        : !root.installed ? (root.security?.placed ? Tr.tr("Could not be read") : Tr.tr("That of Muda is not set up"))
        : root.security.system.firewall ? (root.security.net.holds === false ? Tr.tr("The rules of the firewall are not loaded.") : Tr.tr("Could not be read")) : Tr.tr("That of Muda is off: it is the switch “Block what comes in”")

    title: Tr.tr("Security")
    Component.onCompleted: root.security?.refresh()

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        NoteText {
            text: root.security?.sentence ?? ""
            bad: Boolean(root.security?.trouble)
        }

        NoteText {
            bad: true
            text: root.security?.error ?? ""
        }

        Group {
            first: true

            RowButton {
                visible: Boolean(root.security?.ready) && (!root.installed || root.security.outdated)
                icon: "admin_panel_settings"
                text: root.security?.outdated ? Tr.tr("Update the system part") : Tr.tr("Set up the system part")
                subtext: Tr.tr("Needed for firewall and tunnels. Asks for your password; nothing is switched on by it")
                disabled: Boolean(root.security?.busy)
                onClicked: root.security.install()
            }

            InfoRow {
                visible: Boolean(root.security?.ready)
                icon: "shield"
                label: Tr.tr("Firewall")
                subtext: root.wallText
                value: root.wallOn ? Tr.tr("On") : ""
            }

            InfoRow {
                visible: (root.security?.left ?? 0) > 0
                icon: "help"
                label: Tr.tr("Does the internet still work?")
                subtext: Tr.trN("Without an answer the change is undone in %n second.", "Without an answer the change is undone in %n seconds.", root.security?.left ?? 0)
                actions: [{ text: Tr.tr("Undo"), run: () => root.security.back() }, { text: Tr.tr("Keep"), run: () => root.security.keep() }]
            }
        }

        Group {
            title: Tr.tr("Mode")

            Repeater {
                model: root.security?.modes ?? []

                RowButton {
                    required property var modelData

                    icon: modelData.icon
                    text: modelData.title
                    subtext: modelData.sub
                    trailingIcon: modelData.name === root.security.mode ? "check_circle" : ""
                    plainEnd: true
                    disabled: root.security.busy
                    onClicked: root.security.setMode(modelData.name)
                }
            }
        }

        Group {
            title: Tr.tr("What belongs to it")

            NavRow {
                icon: "vpn_key"
                text: Tr.tr("Tunnels")
                subtext: root.security?.tunnels.length > 0 ? root.security.tunnels.map(t => t.name).join(", ") : Tr.tr("None yet. An app in a tunnel does not show your address")
                onClicked: root.nState.openSubPage("security/TunnelsPage.qml")
            }

            NavRow {
                icon: "apps"
                text: Tr.tr("Apps")
                subtext: Tr.tr("Which way each one goes, mail accounts apart")
                onClicked: root.nState.openSubPage("security/SecurityAppsPage.qml")
            }

            NavRow {
                icon: "checklist"
                text: Tr.tr("Check this computer")
                subtext: Tr.tr("What is open, and whether a tunnel leaks")
                onClicked: root.nState.openSubPage("security/CheckPage.qml")
            }
        }

        Group {
            title: Tr.tr("This network")

            ToggleRow {
                enabled: root.installed && root.security.state.network !== "" && !root.security.state.open
                icon.name: "home"
                text: root.security?.state.network ? Tr.tr("%1 is a home network").arg(root.security.state.network) : Tr.tr("This is a home network")
                subtext: root.security?.state.open ? root.security.explain("open") : root.security?.state.network ? Tr.tr("Your phone and your other computers may reach this one here") : Tr.tr("There is no network now")
                checked: Boolean(root.security?.state.home)
                onToggled: root.security.trust(checked)
            }

            ToggleRow {
                enabled: root.installed
                icon.name: "lock"
                text: Tr.tr("Go to Private in other networks")
                subtext: Tr.tr("By itself from Normal. Going back is up to you")
                checked: Boolean(root.security?.state.auto)
                onToggled: root.security.setOption("auto", checked)
            }

            RowButton {
                icon: "hotel"
                text: Tr.tr("Sign-in page of a hotel")
                subtext: root.security?.signInText ?? ""
                disabled: !root.installed
                onClicked: root.security.signIn()
            }
        }

        Group {
            title: Tr.tr("This computer")

            Repeater {
                model: root.security?.switches ?? []

                ToggleRow {
                    required property var modelData

                    enabled: root.installed && !root.security.busy
                    text: modelData.title
                    subtext: modelData.sub
                    checked: modelData.on
                    onToggled: root.security.setSystem(modelData.key, checked)
                }
            }

            ChoiceRow {
                enabled: root.installed
                menuOnTop: true
                icon: "globe"
                label: Tr.tr("Encrypted names (DNS)")
                subtext: Tr.tr("Hides from the network which sites you look up")
                choices: root.security?.dnsChoices ?? []
                value: root.security?.dns
                onPicked: value => root.security.setSystem("dns", value)
            }
        }

        Group {
            title: Tr.tr("Files")

            RowButton {
                icon: "cleaning_services"
                text: Tr.tr("Copy a file without hidden data")
                subtext: root.security?.tools.mat2 ? Tr.tr("Place, names, camera. The file itself stays as it is") : Tr.tr("Needs mat2, which is not installed")
                disabled: !root.security?.tools.mat2
                onClicked: root.security.pickClean()
            }

            TextFieldRow {
                id: password

                visible: Boolean(root.security?.tools.gocryptfs) && root.security.vault !== "open"
                label: root.security?.vault === "none" ? Tr.tr("New vault: a password for it") : Tr.tr("Open the vault")
                subtext: Tr.tr("An encrypted folder, Vault. It closes when you lock the screen or after 15 minutes. Without the password it cannot be opened by anybody")
                secret: true
                onAccepted: root.security.vault === "none" ? again.takeKeys() : root.openVault("open")
            }

            TextFieldRow {
                id: again

                visible: password.visible && root.security.vault === "none"
                label: Tr.tr("Once more")
                subtext: again.text !== "" && again.text !== password.text ? Tr.tr("They are not the same") : ""
                secret: true
                onAccepted: {
                    if (again.text === password.text)
                        root.openVault("create");
                }
            }

            RowButton {
                visible: root.security?.vault === "open"
                icon: "lock"
                text: Tr.tr("Close the vault")
                subtext: Tr.tr("It is open in your home folder")
                onClicked: root.security.setVault("close", "")
            }

            RowButton {
                visible: Boolean(root.security?.panicked)
                icon: "wifi"
                text: Tr.tr("Bring the network back")
                disabled: Boolean(root.security?.busy)
                onClicked: root.security.panic()
            }

            ConfirmRow {
                visible: !root.security?.panicked
                icon: "emergency_home"
                action: Tr.tr("Close everything now")
                question: Tr.tr("Press again")
                subtext: Tr.tr("Network off; private apps, vault and clipboard closed")
                onConfirmed: root.security.panic()
            }
        }

        Group {
            title: Tr.tr("What this does not do")

            NoteText {
                text: (root.security?.limits ?? []).join("\n")
            }

            ConfirmRow {
                visible: root.installed
                action: Tr.tr("Remove the system part")
                question: Tr.tr("Press again: all protection goes off")
                subtext: Tr.tr("Everything goes back to how it was. Your tunnels stay")
                onConfirmed: root.security.uninstall()
            }
        }
    }
}
