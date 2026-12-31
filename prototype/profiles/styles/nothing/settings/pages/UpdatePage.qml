// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import ".."

// System update: the number in dots, one button, what waits, and the ways back
Column {
    id: root

    property var kit: null
    property var nState: null
    property var sys: null
    property var services: null

    readonly property var updates: root.services?.updates ?? null
    readonly property var chosen: root.updates?.settings ?? ({})
    readonly property string level: root.updates?.level ?? "none"
    readonly property bool bad: ["broken", "failed", "warning"].includes(root.level)
    // What is open; and what was pressed once and asks
    property string opened: ""
    property string asked: ""

    spacing: 18

    function tr(text: string): string {
        return root.kit ? root.kit.tr(text) : text;
    }

    function turn(name: string): void {
        root.opened = root.opened === name ? "" : name;
    }

    // A pill that has to be pressed twice
    function twice(name: string, text: string, off: bool, run: var): var {
        const sure = root.asked === name;
        return {
            text: sure ? root.tr("Sure?") : text,
            bad: sure,
            off,
            run: () => {
                if (sure)
                    run();
                root.asked = sure ? "" : name;
            }
        };
    }

    onUpdatesChanged: root.updates?.refresh()
    Component.onCompleted: {
        root.updates?.refresh();
        root.updates?.readPast();
    }

    Timer {
        running: root.asked !== ""
        interval: 6000
        onTriggered: root.asked = ""
    }

    Item {
        width: root.width
        height: hero.height

        Column {
            id: hero

            width: parent.width
            spacing: 10

            Text {
                width: parent.width
                text: root.updates?.running ? root.updates.progress >= 0 ? `${Math.round(root.updates.progress * 100)}%` : "..." : root.updates?.looking || root.level === "building" ? "..." : root.level === "restart" ? root.tr("Restart") : root.bad ? "!" : String(root.updates?.count ?? 0)
                color: (root.bad ? root.kit?.danger : root.kit?.fg) ?? "#f2f2f2"
                font {
                    family: root.kit?.dotFont ?? "Doto"
                    pixelSize: 64
                    weight: Font.Black
                    variableAxes: ({ "ROND": 100, "wght": 900 })
                }
            }
            Text {
                width: parent.width
                text: root.updates?.looking ? root.tr("Checking for updates...") : root.updates?.headline ?? ""
                color: root.kit?.fg ?? "#f2f2f2"
                font.family: root.kit?.fontFamily ?? "Space Grotesk"
                font.pixelSize: 18
                font.weight: Font.Medium
                wrapMode: Text.Wrap
            }
            Text {
                width: parent.width
                visible: text !== ""
                text: root.updates?.sentence ?? ""
                textFormat: Text.PlainText
                color: root.kit?.subfg ?? "#8c8c8c"
                font.family: root.kit?.monoFont ?? "Space Mono"
                font.pixelSize: 12
                wrapMode: Text.Wrap
            }
            Dots {
                visible: Boolean(root.updates?.running)
                kit: root.kit
                width: parent.width
                // Full is good here, not the red of a full disk
                level: Math.min(0.9, root.updates?.progress ?? 0)
            }
            Flow {
                width: parent.width
                spacing: 8

                Pill {
                    visible: (root.updates?.count ?? 0) > 0 && !root.updates.running && root.level !== "restart"
                    kit: root.kit
                    enabled: Boolean(root.updates?.canInstall)
                    text: root.tr("Update everything")
                    onClicked: root.updates.install()
                }
                Pill {
                    visible: Boolean(root.updates?.running && !root.updates.showing)
                    kit: root.kit
                    text: root.tr("Show progress")
                    onClicked: root.updates.showing = true
                }
                Pill {
                    visible: root.level === "restart"
                    kit: root.kit
                    text: root.tr("Restart now")
                    onClicked: root.updates.restartNow()
                }
                Pill {
                    visible: root.level === "failed" || root.level === "broken"
                    kit: root.kit
                    text: root.tr("Close")
                    onClicked: root.updates.dismiss()
                }
                Pill {
                    visible: Boolean(root.updates?.looking && !root.updates.running)
                    kit: root.kit
                    text: root.tr("Stop")
                    onClicked: root.updates.stopLooking()
                }
                Pill {
                    visible: root.level !== "none" && !root.updates?.running && !root.updates?.looking
                    kit: root.kit
                    enabled: !root.updates?.busy
                    text: root.tr("Check now")
                    onClicked: root.updates.look()
                }
            }
            Words {
                id: fault

                x: 0
                width: parent.width
                kit: root.kit
                bad: true
                text: [root.updates?.error ?? "", root.updates?.found.errors?.system ? root.updates.explain(root.updates.found.errors.system, "") : "", root.updates?.found.trouble ?? "", ...(root.updates?.leftovers ?? [])].filter(Boolean).join("\n")
            }
            Pill {
                visible: root.services?.session?.needsRootCopy(fault.text) ?? false
                kit: root.kit
                text: root.tr("Set up")
                onClicked: root.services.session.rootCopy()
            }
        }
    }

    Group {
        kit: root.kit
        visible: (root.updates?.news.length ?? 0) > 0
        title: root.tr("News of Arch")

        Repeater {
            model: root.updates?.news ?? []

            Column {
                id: story

                required property var modelData
                readonly property bool urgent: modelData.hand && !modelData.read
                readonly property bool open: urgent || root.opened === modelData.id

                width: parent?.width ?? 0

                Line {
                    kit: root.kit
                    icon: story.urgent ? "priority_high" : "info"
                    title: story.modelData.title
                    sub: story.urgent ? root.tr("Read this first") : ""
                    bad: story.urgent
                    value: root.updates.dayText(story.modelData.at)
                    clickable: true
                    onClicked: root.turn(story.modelData.id)
                }
                Words {
                    kit: root.kit
                    text: story.open ? story.modelData.text : ""
                }
                Row {
                    visible: story.open
                    spacing: 8
                    bottomPadding: 10

                    Pill {
                        visible: story.urgent
                        kit: root.kit
                        text: root.tr("I have read it")
                        onClicked: root.updates.readNews(story.modelData.id)
                    }
                    Pill {
                        kit: root.kit
                        text: root.tr("Open the page")
                        onClicked: root.updates.openNews(story.modelData)
                    }
                }
            }
        }
    }

    Repeater {
        model: root.updates?.groups ?? []

        Group {
            id: group

            required property var modelData
            readonly property bool whole: root.opened === modelData.key || modelData.items.length <= 6

            kit: root.kit
            title: modelData.title

            Repeater {
                model: group.whole ? group.modelData.items : group.modelData.items.slice(0, 5)

                Line {
                    required property var modelData

                    kit: root.kit
                    title: modelData.name
                    sub: root.updates.versions(modelData)
                    value: root.updates.sizeText(modelData.size ?? 0) || modelData.text || ""
                }
            }
            Line {
                visible: !group.whole
                kit: root.kit
                title: root.tr("Show all %1").arg(group.modelData.items.length)
                clickable: true
                onClicked: root.turn(group.modelData.key)
            }
        }
    }

    Group {
        kit: root.kit
        visible: (root.updates?.firmware.length ?? 0) > 0
        title: root.tr("Firmware")

        Repeater {
            model: root.updates?.firmware ?? []

            Line {
                required property var modelData

                kit: root.kit
                icon: "memory"
                title: modelData.name
                sub: `${root.updates.versions(modelData)}\n${root.tr("Do not switch the computer off meanwhile.")}`
                actions: [root.twice(modelData.id, root.tr("Install"), root.updates.busy, () => root.updates.installFirmware(modelData.id))]
            }
        }
    }

    Group {
        kit: root.kit
        z: 4
        title: root.tr("When")

        Choice {
            kit: root.kit
            title: root.tr("Look for updates")
            sub: root.tr("Nothing of the system is installed without you")
            choices: root.updates?.everyChoices ?? []
            value: root.chosen.every ?? 0
            onPicked: value => root.updates.set("every", value)
        }
        Toggle {
            kit: root.kit
            title: root.tr("Hours in which it waits")
            sub: root.tr("No looking, no notices, no building")
            on: Boolean(root.chosen.quiet)
            onMoved: on => root.updates.set("quiet", on)
        }
        Choice {
            kit: root.kit
            visible: Boolean(root.chosen.quiet)
            title: root.tr("From")
            choices: root.updates?.hourChoices ?? []
            value: root.chosen.quietFrom
            onPicked: value => root.updates.set("quietFrom", value)
        }
        Choice {
            kit: root.kit
            visible: Boolean(root.chosen.quiet)
            title: root.tr("Until")
            choices: root.updates?.hourChoices ?? []
            value: root.chosen.quietTo
            onPicked: value => root.updates.set("quietTo", value)
        }
        Toggle {
            kit: root.kit
            title: root.tr("Pause for a week")
            sub: root.updates?.paused ? root.tr("Until %1").arg(root.updates.dayText(root.chosen.pausedUntil)) : ""
            on: Boolean(root.updates?.paused)
            onMoved: on => root.updates.pause(on ? 7 : 0)
        }
    }

    Group {
        kit: root.kit
        title: root.tr("What belongs to it")

        Toggle {
            kit: root.kit
            enabled: Boolean(root.updates?.tools.aur)
            title: root.tr("Programs from the AUR")
            sub: root.updates?.tools.aur ? root.tr("With %1. Built from what other users wrote; nobody checks it").arg(root.updates.tools.aur) : root.tr("Needs paru or yay")
            on: Boolean(root.updates?.tools.aur && root.chosen.aur)
            onMoved: on => root.updates.set("aur", on)
        }
        Toggle {
            kit: root.kit
            enabled: Boolean(root.updates?.tools.flatpak)
            title: root.tr("Flatpak programs")
            on: Boolean(root.updates?.tools.flatpak && root.chosen.flatpak)
            onMoved: on => root.updates.set("flatpak", on)
        }
    }

    Group {
        kit: root.kit
        title: root.tr("Ways back")

        Words {
            kit: root.kit
            text: root.updates?.waysText ?? ""
        }
        Words {
            kit: root.kit
            text: root.updates?.run.kind === "back" && root.updates.run.state === "done" ? root.tr("Done. The old state is used from the next start on; restart now. The one of today stays as %1").arg(root.updates.run.kept || "-") : ""
        }
        Line {
            visible: Boolean(root.updates?.ways.started)
            kit: root.kit
            title: root.tr("Keep the state you started")
            sub: root.tr("Restore point %1 runs now, only until the next start").arg(root.updates?.ways.started ?? "")
            actions: [root.twice("started", root.tr("Keep"), Boolean(root.updates?.busy), () => root.updates.goBack(root.updates.ways.started))]
        }
        Toggle {
            kit: root.kit
            visible: Boolean(root.updates?.hasPoints)
            title: root.tr("Restore point before each update")
            sub: root.tr("If it cannot be made, the update does not start")
            on: Boolean(root.updates?.settings.point)
            onMoved: on => root.updates.set("point", on)
        }
        Line {
            kit: root.kit
            icon: "history"
            title: root.tr("Restore points")
            sub: root.updates?.ways.at > 0 ? root.tr("Seen: %1").arg(root.updates.timeText(root.updates.ways.at)) : ""
            actions: root.updates?.hasPoints ? [{ text: root.tr("Look"), off: root.updates.busy, run: () => root.updates.findPoints() }, { text: root.tr("Make one"), off: root.updates.busy, run: () => root.updates.makePoint() }] : root.updates?.ways.canPrepare ? [{ text: root.tr("Set up"), off: root.updates.busy, run: () => root.updates.prepare() }] : []
        }
        Repeater {
            model: root.updates?.points ?? []

            Line {
                required property var modelData

                kit: root.kit
                title: modelData.text || root.tr("Restore point %1").arg(modelData.id)
                sub: modelData.date
                actions: [root.twice("point" + modelData.id, root.tr("Go back"), root.updates.busy, () => root.updates.goBack(modelData.id))]
            }
        }
        Line {
            kit: root.kit
            icon: "power"
            title: root.tr("When the computer starts")
            sub: root.updates?.menuText ?? ""
            actions: root.updates?.ways.menu === "off" ? [{ text: root.tr("Turn on"), off: root.updates.busy, run: () => root.updates.showInMenu() }] : []
        }
        Line {
            kit: root.kit
            icon: "update"
            title: root.tr("Undo the last update")
            sub: root.updates?.undoText ?? ""
            actions: [root.twice("undo", root.tr("Undo"), !(root.updates?.undo.count > 0) || root.updates.undo.missing.length > 0 || root.updates.busy, () => root.updates.undoLast())]
        }
    }

    Group {
        kit: root.kit
        title: "Muda"

        Line {
            kit: root.kit
            title: root.tr("Version of the desktop")
            sub: root.updates?.mudaText ?? ""
            actions: root.updates?.newMuda ? [{ text: root.tr("Update"), off: root.updates.busy || root.updates.newMuda.signed === "no", run: () => root.updates.updateMuda() }] : []
        }
        Words {
            kit: root.kit
            text: (root.updates?.newMuda?.notes ?? []).slice(0, 12).map(n => "• " + n).join("\n")
        }
        Line {
            kit: root.kit
            visible: Boolean(root.services?.whatsNew?.available)
            title: root.tr("What is new")
            sub: root.tr("In this version of Muda")
            actions: [{ text: root.tr("Show"), run: () => root.services.whatsNew.show() }]
        }
        Toggle {
            kit: root.kit
            enabled: Boolean(root.updates?.muda.release)
            title: root.tr("Install new versions by itself")
            sub: root.tr("Built and checked in the background, used after the next sign in. The one before stays")
            on: Boolean(root.chosen.autoMuda)
            onMoved: on => root.updates.set("autoMuda", on)
        }
        Line {
            kit: root.kit
            title: root.tr("The Muda of before")
            sub: root.updates?.muda.previous?.length > 0 ? root.updates.muda.previous[0] : root.tr("There is none")
            actions: root.updates?.muda.previous?.length > 0 ? [root.twice("muda", root.tr("Go back"), root.updates.busy, () => root.updates.mudaBack())] : []
        }
        Line {
            kit: root.kit
            title: root.tr("Check that every part loads")
            sub: root.updates?.broken === null ? root.tr("This happens by itself after each update") : root.updates?.broken?.length === 0 ? root.tr("Everything loads") : root.updates?.sentence ?? ""
            actions: [{ text: root.tr("Check"), off: Boolean(root.updates?.busy), run: () => root.updates.check() }]
        }
    }

    Group {
        kit: root.kit
        visible: (root.updates?.pacnew.length ?? 0) > 0
        title: root.tr("Settings files")

        Words {
            kit: root.kit
            text: root.tr("You changed these files, so an update did not replace them. Yours stay in use until you choose")
        }
        Repeater {
            model: root.updates?.pacnew ?? []

            Column {
                id: file

                required property string modelData
                readonly property bool open: root.updates.difference?.file === modelData

                width: parent?.width ?? 0

                Line {
                    kit: root.kit
                    title: file.modelData.replace(/\.pacnew$/, "")
                    actions: file.open ? [{ text: root.tr("Keep mine"), run: () => root.updates.settle(file.modelData, false) }, { text: root.tr("Take the new one"), run: () => root.updates.settle(file.modelData, true) }] : [{ text: root.tr("Compare"), off: root.updates.busy, run: () => root.updates.showDifference(file.modelData) }]
                }
                Words {
                    kit: root.kit
                    font.family: root.kit?.monoFont ?? "Space Mono"
                    text: file.open ? root.updates.difference.text || root.tr("They are the same") : ""
                }
            }
        }
    }

    Group {
        kit: root.kit
        title: root.tr("History")

        Repeater {
            model: (root.updates?.past ?? []).slice(0, 6)

            Column {
                id: day

                required property var modelData
                readonly property string key: "day" + modelData.at

                width: parent?.width ?? 0

                Line {
                    kit: root.kit
                    title: root.updates.timeText(day.modelData.at)
                    value: root.tr("%1 packages").arg(day.modelData.count)
                    clickable: true
                    onClicked: root.turn(day.key)
                }
                Words {
                    kit: root.kit
                    text: root.opened === day.key ? day.modelData.items.map(p => `${p.name}  ${p.from} → ${p.to}`).join("\n") : ""
                }
            }
        }
    }
}
