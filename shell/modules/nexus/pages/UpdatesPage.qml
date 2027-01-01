// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import Caelestia.I18n
import qs.modules.nexus
import qs.modules.nexus.common
import qs.utils

// Am I up to date, what will happen, and can I go back
RowsPage {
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

    SettingRows {
        visible: (root.updates?.stillOld?.programs.length ?? 0) > 0
        title: Tr.tr("Still running in their old version")
        table: [
            {
                each: () => root.updates?.stillOld?.programs,
                row: oldOne => ({ icon: "apps", text: oldOne.name, actions: [{ text: root.updates.stillOld.buttonText(oldOne.pid), run: () => root.updates.stillOld.press(oldOne) }] })
            }
        ]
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

        SettingRows {
            id: group
            required property var modelData
            readonly property int amount: group.modelData.items.length
            readonly property bool whole: root.opened === group.modelData.key || group.amount <= 6
            title: `${group.modelData.title} (${group.amount})`
            table: [
                {
                    each: () => group.whole ? group.modelData.items : group.modelData.items.slice(0, 5),
                    row: one => ({
                        icon: ({ kernel: "restart_alt", driver: "memory", desktop: "desktop_windows" })[one.kind] ?? "deployed_code", text: one.name,
                        about: root.updates.versions(one),
                        value: root.updates.sizeText(one.size ?? 0) || (one.text ?? "")
                    })
                },
                { icon: "expand_more", text: () => Tr.tr("Show all %1").arg(group.amount), shown: () => !group.whole, run: () => root.turn(group.modelData.key) }
            ]
        }
    }

    NoteText {
        text: (root.updates?.found.ignored?.length ?? 0) > 0 ? Tr.tr("Left out by your pacman.conf: %1").arg(root.updates.found.ignored.join(", ")) : ""
    }

    SettingRows {
        visible: (root.updates?.firmware.length ?? 0) > 0
        title: Tr.tr("Firmware")
        table: [
            {
                each: () => root.updates?.firmware,
                row: one => ({
                    id: one.id,
                    icon: "developer_board", text: `${one.name}: ${root.updates.versions(one)}`,
                    about: (one.text ?? "").split("\n")[0] || Tr.tr("Not part of the big button: a power cut in the middle can break the device"),
                    off: () => root.updates.busy, sure: Tr.tr("Press again. Do not switch the computer off meanwhile"), calm: true,
                    run: () => root.updates.installFirmware(one.id)
                })
            }
        ]
    }

    Group {
        title: Tr.tr("Muda")

        RowTable {
            table: [
                {
                    icon: "auto_awesome", text: Tr.tr("Version of the desktop"), about: () => root.updates?.mudaText,
                    actions: () => root.updates?.newMuda ? [{ text: Tr.tr("Update"), off: root.updates.busy || root.updates.newMuda.signed === "no", run: () => root.updates.updateMuda() }] : []
                }
            ]
        }

        NoteText {
            text: (root.updates?.newMuda?.notes ?? []).slice(0, 12).map(n => "• " + n).join("\n")
            textFormat: Text.PlainText
        }

        RowTable {
            table: [
                {
                    icon: "auto_awesome", text: Tr.tr("What is new"), about: Tr.tr("In this version of Muda"),
                    shown: () => Boolean(SettingsKit.services?.whatsNew?.available), run: () => SettingsKit.services.whatsNew.show()
                },
                {
                    icon: "download", text: Tr.tr("Install new versions of Muda by itself"),
                    about: Tr.tr("Built and checked in the background, used after the next sign in. The one before stays"),
                    off: () => !root.updates?.muda.release || Boolean(root.updates?.beta), get: () => !root.updates?.beta && root.updates?.settings.autoMuda, set: on => root.updates.set("autoMuda", on)
                },
                {
                    icon: "science", text: Tr.tr("Beta versions"),
                    about: Tr.tr("Development checkpoints before they become a release; installed only when you press Update"),
                    off: () => !root.updates?.muda.release || Boolean(root.updates?.busy), get: () => Boolean(root.updates?.beta), set: on => root.updates.setBeta(on)
                },
                {
                    icon: "checklist", text: Tr.tr("Check that every part loads"),
                    about: () => root.updates?.broken === null ? Tr.tr("This happens by itself after each update") : root.updates?.broken?.length === 0 ? Tr.tr("Everything loads") : root.updates?.sentence ?? "",
                    off: () => Boolean(root.updates?.busy), run: () => root.updates.check()
                }
            ]
        }
    }

    SettingRows {
        title: Tr.tr("When")
        table: [
            {
                icon: "update", text: Tr.tr("Look for updates"), about: Tr.tr("Nothing of the system is installed without you"),
                choices: () => root.updates?.everyChoices ?? [], get: () => root.updates?.settings.every ?? 0, set: value => root.updates.set("every", value)
            },
            {
                icon: "schedule", text: Tr.tr("Hours in which it waits"), about: Tr.tr("No looking, no notices, no building"),
                get: () => root.updates?.settings.quiet, set: on => root.updates.set("quiet", on)
            },
            {
                text: Tr.tr("From"),
                shown: () => Boolean(root.updates?.settings.quiet), choices: () => root.updates?.hourChoices ?? [], get: () => root.updates?.settings.quietFrom ?? 9,
                set: value => root.updates.set("quietFrom", value)
            },
            {
                text: Tr.tr("Until"),
                shown: () => Boolean(root.updates?.settings.quiet), choices: () => root.updates?.hourChoices ?? [], get: () => root.updates?.settings.quietTo ?? 18,
                set: value => root.updates.set("quietTo", value)
            },
            {
                icon: "pause", text: Tr.tr("Pause updates"),
                about: () => root.updates?.paused ? Tr.tr("Until %1").arg(root.updates.dayText(root.updates.settings.pausedUntil)) : "",
                choices: () => root.updates?.paused ? [{ text: Tr.tr("Resume updates"), value: 0 }, { text: Tr.tr("Paused"), value: 1 }] : [{ text: Tr.tr("Not paused"), value: 0 }, { text: Tr.tr("Pause for 1 week"), value: 7 }, { text: Tr.tr("Pause for 2 weeks"), value: 14 }],
                get: () => root.updates?.paused ? 1 : 0,
                set: value => {
                    if (value !== 1)
                        root.updates.pause(value);
                }
            }
        ]
    }

    SettingRows {
        title: Tr.tr("What belongs to it")
        page: root
        table: [
            {
                icon: "apps", text: Tr.tr("Programs from the AUR"),
                about: () => root.updates?.tools.aur ? Tr.tr("With %1. Built from what other users wrote; nobody checks it").arg(root.updates.tools.aur) : Tr.tr("Needs paru or yay"),
                off: () => !root.updates?.tools.aur, get: () => root.updates?.tools.aur && root.updates.settings.aur, set: on => root.updates.set("aur", on)
            },
            {
                icon: "apps", text: Tr.tr("Flatpak programs"),
                off: () => !root.updates?.tools.flatpak, get: () => root.updates?.tools.flatpak && root.updates.settings.flatpak,
                set: on => root.updates.set("flatpak", on)
            },
            { icon: "settings_backup_restore", text: Tr.tr("Restore points and ways back"), about: () => root.updates?.waysText ?? "", page: "updates/WaysBackPage.qml" },
            {
                icon: "difference", text: Tr.tr("Settings files with a new version"),
                about: () => root.updates?.pacnew.length > 0 ? Tr.tr("%1 wait for you to choose").arg(root.updates.pacnew.length) : Tr.tr("None"),
                page: "updates/FilesPage.qml"
            },
            { icon: "history", text: Tr.tr("Update history"), about: () => root.updates?.last > 0 ? root.updates.dayText(root.updates.last) : "", page: "updates/HistoryPage.qml" }
        ]
    }
}
