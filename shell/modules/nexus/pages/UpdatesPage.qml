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
import qs.utils

// Am I up to date, what will happen, and can I go back
PageBase {
    id: root

    readonly property var updates: SettingsKit.services?.updates ?? null
    readonly property string level: root.updates?.level ?? "none"
    readonly property bool bad: ["broken", "failed", "warning"].includes(root.level)
    readonly property bool running: Boolean(root.updates?.running)
    readonly property bool looking: Boolean(root.updates?.looking)
    readonly property bool stuck: root.level === "broken" || root.level === "failed"
    property string opened: ""

    function turn(id: string): void {
        root.opened = root.opened === id ? "" : id;
    }

    title: Tr.tr("Updates")
    Component.onCompleted: root.updates?.refresh()

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        StateHead {
            icon: ({ working: "sync", broken: "error", failed: "error", restart: "restart_alt", session: "logout", warning: "warning", waiting: "download", fine: "verified" })[root.level] ?? "update"
            mark: root.running ? `${Math.round(root.updates.progress * 100)}%` : root.looking ? "..." : root.level === "restart" ? Tr.tr("Restart") : root.bad ? "!" : String(root.updates?.count ?? 0)
            text: root.looking ? Tr.tr("Checking for updates...") : root.updates?.headline ?? ""
            subtext: root.updates?.sentence ?? ""
            level: root.running ? root.updates.progress : -1
            bad: root.bad
            actions: [
                { when: root.running && !root.updates.showing, text: Tr.tr("Show progress"), run: () => root.updates.showing = true },
                { when: (root.updates?.count ?? 0) > 0 && !root.running && root.level !== "restart", main: true, off: !root.updates?.canInstall, text: root.updates?.anywayText || Tr.tr("Update everything"), run: () => root.updates.install() },
                { when: root.level === "restart", main: true, text: Tr.tr("Restart now"), run: () => root.updates.restartNow() },
                { when: Boolean(root.updates?.needsRootCopy), main: true, text: Tr.tr("Set up"), run: () => AppRun.rootCopy() },
                { when: Boolean(root.updates?.wantsRoom), main: true, text: Tr.tr("Make room"), run: () => root.updates.makeRoom() },
                { when: root.stuck, text: Tr.tr("Ways back"), run: () => root.nState.openSubPage("updates/WaysBackPage.qml") },
                { when: root.stuck, text: Tr.tr("Close"), run: () => root.updates.dismiss() },
                { when: root.looking && !root.running, text: Tr.tr("Stop"), run: () => root.updates.stopLooking() },
                { when: root.level !== "none" && !root.running && !root.looking, off: Boolean(root.updates?.busy), text: Tr.tr("Check now"), run: () => root.updates.look() }
            ].filter(a => a.when)
        }

        NoteText {
            bad: true
            text: [root.updates?.error ?? "", root.updates?.found.errors?.system ? root.updates.explain(root.updates.found.errors.system, "") : "", root.updates?.found.trouble ?? "", ...(root.updates?.leftovers ?? [])].filter(Boolean).join("\n")
        }

        NoteText {
            bad: true
            text: root.updates?.stillOld?.trouble ?? ""
        }

        Group {
            visible: (root.updates?.stillOld?.programs.length ?? 0) > 0
            title: Tr.tr("Still running in their old version")

            Repeater {
                model: root.updates?.stillOld?.programs ?? []

                InfoRow {
                    id: oldOne

                    required property var modelData

                    icon: "apps"
                    label: oldOne.modelData.name
                    actions: [{ text: root.updates.stillOld.buttonText(oldOne.modelData.pid), run: () => root.updates.stillOld.press(oldOne.modelData) }]
                }
            }
        }

        Group {
            visible: (root.updates?.news.length ?? 0) > 0
            title: Tr.tr("News of Arch since the last update")

            Repeater {
                model: root.updates?.news ?? []

                FoldRow {
                    id: story

                    required property var modelData
                    readonly property bool urgent: story.modelData.hand && !story.modelData.read

                    icon: story.urgent ? "front_hand" : "article"
                    text: story.modelData.title
                    subtext: story.urgent ? Tr.tr("Read this first") : ""
                    value: root.updates.dayText(story.modelData.at)
                    open: story.urgent || root.opened === story.modelData.id
                    actions: story.open ? [
                        ...(story.urgent ? [{ icon: "check", text: Tr.tr("I have read it"), run: () => root.updates.readNews(story.modelData.id) }] : []),
                        { icon: "open_in_new", text: Tr.tr("Open the page"), run: () => root.updates.openNews(story.modelData) }
                    ] : []
                    onClicked: root.turn(story.modelData.id)

                    NoteText {
                        text: story.modelData.text
                        textFormat: Text.PlainText
                    }
                }
            }
        }

        Repeater {
            model: root.updates?.groups ?? []

            Group {
                id: group

                required property var modelData
                readonly property int amount: group.modelData.items.length
                readonly property bool whole: root.opened === group.modelData.key || group.amount <= 6

                title: `${group.modelData.title} (${group.amount})`

                Repeater {
                    model: group.whole ? group.modelData.items : group.modelData.items.slice(0, 5)

                    InfoRow {
                        required property var modelData

                        icon: ({ kernel: "restart_alt", driver: "memory", desktop: "desktop_windows" })[modelData.kind] ?? "deployed_code"
                        label: modelData.name
                        subtext: root.updates.versions(modelData)
                        value: root.updates.sizeText(modelData.size ?? 0) || (modelData.text ?? "")
                    }
                }

                RowButton {
                    visible: !group.whole
                    icon: "expand_more"
                    text: Tr.tr("Show all %1").arg(group.amount)
                    onClicked: root.turn(group.modelData.key)
                }
            }
        }

        NoteText {
            text: (root.updates?.found.ignored?.length ?? 0) > 0 ? Tr.tr("Left out by your pacman.conf: %1").arg(root.updates.found.ignored.join(", ")) : ""
        }

        Group {
            visible: (root.updates?.firmware.length ?? 0) > 0
            title: Tr.tr("Firmware")

            Repeater {
                model: root.updates?.firmware ?? []

                ConfirmRow {
                    required property var modelData

                    icon: "developer_board"
                    iconLabel.color: Colours.palette.onSurfaceVariant
                    action: `${modelData.name}: ${root.updates.versions(modelData)}`
                    question: Tr.tr("Press again. Do not switch the computer off meanwhile")
                    subtext: (modelData.text ?? "").split("\n")[0] || Tr.tr("Not part of the big button: a power cut in the middle can break the device")
                    disabled: root.updates.busy
                    onConfirmed: root.updates.installFirmware(modelData.id)
                }
            }
        }

        Group {
            title: Tr.tr("Muda")

            InfoRow {
                icon: "auto_awesome"
                label: Tr.tr("Version of the desktop")
                subtext: root.updates?.mudaText ?? ""
                actions: root.updates?.newMuda ? [{ text: Tr.tr("Update"), off: root.updates.busy || root.updates.newMuda.signed === "no", run: () => root.updates.updateMuda() }] : []
            }

            NoteText {
                text: (root.updates?.newMuda?.notes ?? []).slice(0, 12).map(n => "• " + n).join("\n")
                textFormat: Text.PlainText
            }

            RowButton {
                visible: Boolean(SettingsKit.services?.whatsNew?.available)
                icon: "auto_awesome"
                text: Tr.tr("What is new")
                subtext: Tr.tr("In this version of Muda")
                onClicked: SettingsKit.services.whatsNew.show()
            }

            ToggleRow {
                enabled: Boolean(root.updates?.muda.release)
                icon.name: "download"
                text: Tr.tr("Install new versions of Muda by itself")
                subtext: Tr.tr("Built and checked in the background, used after the next sign in. The one before stays")
                checked: Boolean(root.updates?.settings.autoMuda)
                onToggled: root.updates.set("autoMuda", checked)
            }

            RowButton {
                icon: "checklist"
                text: Tr.tr("Check that every part loads")
                subtext: root.updates?.broken === null ? Tr.tr("This happens by itself after each update") : root.updates?.broken?.length === 0 ? Tr.tr("Everything loads") : root.updates?.sentence ?? ""
                disabled: Boolean(root.updates?.busy)
                onClicked: root.updates.check()
            }
        }

        Group {
            title: Tr.tr("When")

            ChoiceRow {
                icon: "update"
                label: Tr.tr("Look for updates")
                subtext: Tr.tr("Nothing of the system is installed without you")
                choices: root.updates?.everyChoices ?? []
                value: root.updates?.settings.every ?? 0
                onPicked: value => root.updates.set("every", value)
            }

            ToggleRow {
                icon.name: "schedule"
                text: Tr.tr("Hours in which it waits")
                subtext: Tr.tr("No looking, no notices, no building")
                checked: Boolean(root.updates?.settings.quiet)
                onToggled: root.updates.set("quiet", checked)
            }

            ChoiceRow {
                visible: Boolean(root.updates?.settings.quiet)
                label: Tr.tr("From")
                choices: root.updates?.hourChoices ?? []
                value: root.updates?.settings.quietFrom ?? 9
                onPicked: value => root.updates.set("quietFrom", value)
            }

            ChoiceRow {
                visible: Boolean(root.updates?.settings.quiet)
                label: Tr.tr("Until")
                choices: root.updates?.hourChoices ?? []
                value: root.updates?.settings.quietTo ?? 18
                onPicked: value => root.updates.set("quietTo", value)
            }

            ChoiceRow {
                icon: "pause"
                label: Tr.tr("Pause updates")
                subtext: root.updates?.paused ? Tr.tr("Until %1").arg(root.updates.dayText(root.updates.settings.pausedUntil)) : ""
                choices: root.updates?.paused ? [{ text: Tr.tr("Resume updates"), value: 0 }, { text: Tr.tr("Paused"), value: 1 }] : [{ text: Tr.tr("Not paused"), value: 0 }, { text: Tr.tr("Pause for 1 week"), value: 7 }, { text: Tr.tr("Pause for 2 weeks"), value: 14 }]
                value: root.updates?.paused ? 1 : 0
                onPicked: value => {
                    if (value !== 1)
                        root.updates.pause(value);
                }
            }
        }

        Group {
            title: Tr.tr("What belongs to it")

            ToggleRow {
                enabled: Boolean(root.updates?.tools.aur)
                icon.name: "apps"
                text: Tr.tr("Programs from the AUR")
                subtext: root.updates?.tools.aur ? Tr.tr("With %1. Built from what other users wrote; nobody checks it").arg(root.updates.tools.aur) : Tr.tr("Needs paru or yay")
                checked: Boolean(root.updates?.tools.aur && root.updates.settings.aur)
                onToggled: root.updates.set("aur", checked)
            }

            ToggleRow {
                enabled: Boolean(root.updates?.tools.flatpak)
                icon.name: "apps"
                text: Tr.tr("Flatpak programs")
                checked: Boolean(root.updates?.tools.flatpak && root.updates.settings.flatpak)
                onToggled: root.updates.set("flatpak", checked)
            }

            NavRow {
                icon: "settings_backup_restore"
                text: Tr.tr("Restore points and ways back")
                subtext: root.updates?.waysText ?? ""
                onClicked: root.nState.openSubPage("updates/WaysBackPage.qml")
            }

            NavRow {
                icon: "difference"
                text: Tr.tr("Settings files with a new version")
                subtext: root.updates?.pacnew.length > 0 ? Tr.tr("%1 wait for you to choose").arg(root.updates.pacnew.length) : Tr.tr("None")
                onClicked: root.nState.openSubPage("updates/FilesPage.qml")
            }

            NavRow {
                icon: "history"
                text: Tr.tr("Update history")
                subtext: root.updates?.last > 0 ? root.updates.dayText(root.updates.last) : ""
                onClicked: root.nState.openSubPage("updates/HistoryPage.qml")
            }
        }
    }
}
