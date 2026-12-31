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
    property string word: ""

    function openVault(verb: string): void {
        if (password.field.text === "")
            return;
        root.security.setVault(verb, password.field.text);
        password.clear();
        again.clear();
    }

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

        RowButton {
            visible: Boolean(root.security?.ready) && (!root.installed || root.security.outdated)
            first: true
            last: true
            icon: "admin_panel_settings"
            text: root.security?.outdated ? Tr.tr("Update the system part") : Tr.tr("Set up the system part")
            subtext: Tr.tr("Needed for firewall and tunnels. Asks for your password; nothing is switched on by it")
            disabled: Boolean(root.security?.busy)
            onClicked: root.security.install()
        }

        RowButton {
            visible: (root.security?.left ?? 0) > 0
            first: true
            icon: "undo"
            text: Tr.tr("Undo the last change")
            subtext: Tr.tr("It is undone by itself in %1 seconds").arg(root.security?.left ?? 0)
            onClicked: root.security.back()
        }

        RowButton {
            visible: (root.security?.left ?? 0) > 0
            last: true
            icon: "check"
            text: Tr.tr("Keep it: the internet still works")
            onClicked: root.security.keep()
        }

        SectionHeader {
            text: Tr.tr("Mode")
        }

        Repeater {
            model: root.security?.modes ?? []

            RowButton {
                required property var modelData
                required property int index

                first: index === 0
                last: index === root.security.modes.length - 1
                icon: modelData.icon
                text: modelData.title
                subtext: modelData.sub
                trailingIcon: modelData.name === root.security.mode ? "check_circle" : ""
                disabled: root.security.busy
                onClicked: root.security.setMode(modelData.name)
            }
        }

        SectionHeader {
            text: Tr.tr("What belongs to it")
        }

        NavRow {
            first: true
            icon: "vpn_key"
            text: Tr.tr("Tunnels")
            subtext: root.security?.tunnels.length > 0 ? root.security.tunnels.map(t => t.name).join(", ") : Tr.tr("None yet. An app in a tunnel does not show your address")
            onClicked: root.nState.openSubPage(1)
        }

        NavRow {
            icon: "apps"
            text: Tr.tr("Apps")
            subtext: Tr.tr("Which way each one goes, mail accounts apart")
            onClicked: root.nState.openSubPage(2)
        }

        NavRow {
            last: true
            icon: "checklist"
            text: Tr.tr("Check this computer")
            subtext: Tr.tr("What is open, and whether a tunnel leaks")
            onClicked: root.nState.openSubPage(3)
        }

        SectionHeader {
            text: Tr.tr("This network")
        }

        ToggleRow {
            first: true
            enabled: root.installed && root.security.state.network !== ""
            text: root.security?.state.network ? Tr.tr("%1 is a home network").arg(root.security.state.network) : Tr.tr("This is a home network")
            subtext: root.security?.state.network ? Tr.tr("Your phone and your other computers may reach this one here") : Tr.tr("There is no network now")
            checked: Boolean(root.security?.state.home)
            onToggled: root.security.trust(checked)
        }

        ToggleRow {
            enabled: root.installed
            text: Tr.tr("Go to Private in other networks")
            subtext: Tr.tr("By itself from Normal. Going back is up to you")
            checked: Boolean(root.security?.state.auto)
            onToggled: root.security.setOption("auto", checked)
        }

        RowButton {
            last: true
            icon: "hotel"
            text: Tr.tr("Sign-in page of a hotel")
            subtext: Tr.tr("One throwaway browser goes out directly for 5 minutes, the rest stays closed")
            disabled: !root.installed
            onClicked: root.security.signIn(5)
        }

        SectionHeader {
            text: Tr.tr("This computer")
        }

        Repeater {
            model: root.security?.switches ?? []

            ToggleRow {
                required property var modelData
                required property int index

                first: index === 0
                enabled: root.installed && !root.security.busy
                text: modelData.title
                subtext: modelData.sub
                checked: modelData.on
                onToggled: root.security.setSystem(modelData.key, checked)
            }
        }

        ChoiceRow {
            last: true
            enabled: root.installed
            menuOnTop: true
            label: Tr.tr("Encrypted names (DNS)")
            subtext: Tr.tr("Hides from the network which sites you look up")
            choices: root.security?.dnsChoices ?? []
            value: root.security?.dns
            onPicked: value => root.security.setSystem("dns", value)
        }

        SectionHeader {
            text: Tr.tr("Files")
        }

        RowButton {
            first: true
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
            field.echoMode: TextInput.Password
            field.onAccepted: root.security.vault === "none" ? again.field.forceActiveFocus() : root.openVault("open")
        }

        TextFieldRow {
            id: again

            visible: password.visible && root.security.vault === "none"
            label: Tr.tr("Once more")
            subtext: again.field.text !== "" && again.field.text !== password.field.text ? Tr.tr("They are not the same") : ""
            field.echoMode: TextInput.Password
            field.onAccepted: {
                if (again.field.text === password.field.text)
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

        ConfirmRow {
            last: true
            icon: "emergency_home"
            action: root.security?.panicked ? Tr.tr("Bring the network back") : Tr.tr("Close everything now")
            question: Tr.tr("Press again")
            subtext: Tr.tr("Network off; private apps, vault and clipboard closed")
            onConfirmed: root.security.panic()
        }

        SectionHeader {
            text: Tr.tr("What this does not do")
        }

        NoteText {
            text: (root.security?.limits ?? []).join("\n")
        }

        ConfirmRow {
            visible: root.installed
            first: true
            last: true
            action: Tr.tr("Remove the system part")
            question: Tr.tr("Press again: all protection goes off")
            subtext: Tr.tr("Everything goes back to how it was. Your tunnels stay")
            onConfirmed: root.security.uninstall()
        }
    }
}
