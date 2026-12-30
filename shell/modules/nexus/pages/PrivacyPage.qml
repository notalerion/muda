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

PageBase {
    id: root

    readonly property var privacy: SettingsKit.services?.privacy ?? null
    readonly property var recent: root.privacy?.recent ?? ({ on: false, days: -1, count: 0 })

    function useOf(kind: string): string {
        const now = (root.privacy?.using ?? []).filter(u => u.kind === kind).map(u => u.app);
        return now.length > 0 ? Tr.tr("In use by %1").arg(now.join(", ")) : Tr.tr("Which apps may use it, and who did");
    }

    function open(kind: string): void {
        root.privacy.opened = kind;
        root.nState.openSubPage(1);
    }

    title: Tr.tr("Privacy")
    Component.onCompleted: {
        root.privacy?.loadRecent();
        root.privacy?.look();
    }

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        SectionHeader {
            first: true
            text: Tr.tr("What apps may use")
        }

        NavRow {
            first: true
            icon: "photo_camera"
            text: Tr.tr("Camera")
            subtext: root.useOf("camera")
            onClicked: root.open("camera")
        }

        NavRow {
            icon: "mic"
            text: Tr.tr("Microphone")
            subtext: root.useOf("microphone")
            onClicked: root.open("microphone")
        }

        NavRow {
            last: true
            icon: "screen_share"
            text: Tr.tr("Screen")
            subtext: root.useOf("screen")
            onClicked: root.open("screen")
        }

        SectionHeader {
            text: Tr.tr("Saved passwords")
        }

        NavRow {
            first: true
            last: true
            icon: "key"
            text: Tr.tr("Passwords of your apps")
            subtext: Tr.tr("What they keep in the keyring")
            onClicked: root.nState.openSubPage(2)
        }

        SectionHeader {
            text: Tr.tr("Recent files")
        }

        ToggleRow {
            first: true
            text: Tr.tr("Remember the files I open")
            subtext: Tr.tr("They appear in the menus of apps")
            checked: root.recent.on
            onToggled: root.privacy.setRecent(checked)
        }

        ChoiceRow {
            enabled: root.recent.on
            menuOnTop: true
            label: Tr.tr("Keep them for")
            fallbackText: Tr.tr("%1 days").arg(root.recent.days)
            choices: [{ text: Tr.tr("1 day"), value: 1 }, { text: Tr.tr("7 days"), value: 7 }, { text: Tr.tr("30 days"), value: 30 }, { text: Tr.tr("Always"), value: -1 }]
            value: root.recent.days
            onPicked: value => root.privacy.setRecentDays(value)
        }

        ConfirmRow {
            last: true
            action: Tr.tr("Clear the list")
            question: Tr.tr("Press again to clear it")
            subtext: root.recent.count > 0 ? Tr.tr("%1 files are in it. The files themselves stay").arg(root.recent.count) : Tr.tr("It is empty")
            disabled: root.recent.count === 0
            onConfirmed: root.privacy.clearRecent()
        }

        SectionHeader {
            text: Tr.tr("This desktop")
        }

        NavRow {
            first: true
            last: true
            icon: "monitor_heart"
            text: Tr.tr("Diagnostics")
            subtext: Tr.tr("Errors and performance, kept on this computer")
            onClicked: root.nState.openSubPage(4)
        }

        NoteText {
            bad: true
            text: root.privacy?.error ?? ""
        }
    }
}
