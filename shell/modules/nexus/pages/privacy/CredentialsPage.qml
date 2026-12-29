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
import qs.modules.nexus
import qs.modules.nexus.common

// What programs keep in the keyring: names only
PageBase {
    id: root

    readonly property var privacy: SettingsKit.services?.privacy ?? null
    property int shown: 40
    readonly property var found: {
        const wanted = search.text.trim().toLowerCase();
        return (root.privacy?.secrets ?? []).filter(s => `${s.label} ${s.user} ${s.where}`.toLowerCase().includes(wanted));
    }

    onFoundChanged: root.shown = 40

    title: Tr.tr("Saved passwords")
    isSubPage: true
    Component.onCompleted: root.privacy?.loadSecrets()

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        NoteText {
            text: root.privacy?.noKeyring ? Tr.tr("No program that keeps passwords is running. GNOME Keyring, KWallet and KeePassXC can do it.") : Tr.tr("Sign-in data that your apps saved for websites, networks and programs.")
        }

        RowButton {
            visible: Boolean(root.privacy?.locked)
            Layout.bottomMargin: Tokens.spacing.medium
            first: true
            last: true
            icon: "lock"
            text: Tr.tr("Unlock the keyring")
            subtext: Tr.tr("It asks for its own password")
            disabled: Boolean(root.privacy?.busy)
            onClicked: root.privacy.unlock()
        }

        NoteText {
            bad: true
            text: root.privacy?.error ?? ""
        }

        SearchBar {
            id: search

            Layout.fillWidth: true
            Layout.bottomMargin: Tokens.spacing.medium
            visible: (root.privacy?.secrets?.length ?? 0) > 8
            placeholderText: Tr.tr("Search")
        }

        InfoRow {
            visible: root.found.length === 0 && !root.privacy?.noKeyring
            first: true
            last: true
            label: root.privacy?.secrets ? Tr.tr("No saved passwords") : Tr.tr("One moment...")
            value: ""
        }

        Repeater {
            model: root.found.slice(0, root.shown)

            NavRow {
                id: entry

                required property var modelData
                required property int index

                first: entry.index === 0
                last: entry.index === root.found.length - 1
                icon: "key"
                text: entry.modelData.label || Tr.tr("Without a name")
                subtext: [entry.modelData.user, entry.modelData.where].filter(Boolean).join(" • ")
                onClicked: {
                    root.nState.selectedSecret = entry.modelData.id;
                    root.nState.openSubPage(3);
                }
            }
        }

        RowButton {
            visible: root.found.length > root.shown
            last: true
            icon: "expand_more"
            text: Tr.tr("Show more")
            onClicked: root.shown += 60
        }
    }
}
