// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import qs.modules.nexus
import qs.modules.nexus.common

PageBase {
    id: root

    readonly property var privacy: SettingsKit.services?.privacy ?? null
    readonly property bool recentOnly: SettingsKit.kit?.table?.page(root.nState.currentPageIdx)?.name === "activity"
    readonly property var recent: root.privacy?.recent ?? ({ on: false, days: -1, count: 0 })

    function useOf(kind: string): string {
        const now = (root.privacy?.using ?? []).filter(u => u.kind === kind).map(u => u.app);
        return now.length > 0 ? Tr.tr("In use by %1").arg(now.join(", ")) : Tr.tr("Which apps may use it, and who did");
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

        Group {
            first: true
            visible: !root.recentOnly
            title: Tr.tr("What apps may use")

            Repeater {
                model: [
                    { kind: "camera", icon: "photo_camera", title: Tr.tr("Camera") },
                    { kind: "microphone", icon: "mic", title: Tr.tr("Microphone") },
                    { kind: "screen", icon: "screen_share", title: Tr.tr("Screen") }
                ]

                NavRow {
                    required property var modelData

                    icon: modelData.icon
                    text: modelData.title
                    subtext: root.useOf(modelData.kind)
                    onClicked: {
                        root.privacy.opened = modelData.kind;
                        root.nState.openSubPage("privacy/AppAccessPage.qml");
                    }
                }
            }
        }

        Group {
            visible: !root.recentOnly
            title: Tr.tr("Internet")

            NavRow {
                icon: "globe"
                text: Tr.tr("What asks the internet")
                subtext: Tr.tr("Whom this desktop asks, when, and what it tells them")
                onClicked: root.nState.openSubPage("privacy/InternetPage.qml")
            }
        }

        Group {
            visible: !root.recentOnly
            title: Tr.tr("Saved passwords")

            NavRow {
                icon: "key"
                text: Tr.tr("Passwords of your apps")
                subtext: Tr.tr("What they keep in the keyring")
                onClicked: root.nState.openSubPage("privacy/CredentialsPage.qml")
            }
        }

        Group {
            first: root.recentOnly
            title: root.recentOnly ? "" : Tr.tr("Recent files")

            ToggleRow {
                icon.name: "history"
                text: Tr.tr("Remember the files I open")
                subtext: Tr.tr("They appear in the launcher, in the file manager and in the menus of apps")
                checked: root.recent.on
                onToggled: root.privacy.setRecent(checked)
            }

            ChoiceRow {
                enabled: root.recent.on
                menuOnTop: true
                icon: "schedule"
                label: Tr.tr("Keep them for")
                fallbackText: Tr.trN("%n day", "%n days", root.recent.days)
                choices: [{ text: Tr.tr("1 day"), value: 1 }, { text: Tr.tr("7 days"), value: 7 }, { text: Tr.tr("30 days"), value: 30 }, { text: Tr.tr("Always"), value: -1 }]
                value: root.recent.days
                onPicked: value => root.privacy.setRecentDays(value)
            }

            ConfirmRow {
                action: Tr.tr("Clear the list")
                question: Tr.tr("Press again to clear it")
                subtext: root.recent.count > 0 ? Tr.trN("%n file is in it. The file itself stays", "%n files are in it. The files themselves stay", root.recent.count) : Tr.tr("It is empty")
                disabled: root.recent.count === 0
                onConfirmed: root.privacy.clearRecent()
            }
        }

        Group {
            visible: !root.recentOnly && SettingsKit.pageIndex("diagnostics") < 0
            title: Tr.tr("This desktop")

            NavRow {
                icon: "monitor_heart"
                text: Tr.tr("Diagnostics")
                subtext: Tr.tr("Errors, performance and reports")
                onClicked: root.nState.openSubPage("privacy/DiagnosticsPage.qml")
            }
        }

        NoteText {
            bad: true
            text: root.privacy?.error ?? ""
        }
    }
}
