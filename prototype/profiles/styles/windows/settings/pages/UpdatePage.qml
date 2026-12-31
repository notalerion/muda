// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import ".."

// Windows Update: state and blue button, what waits, More options
Page {
    id: root

    readonly property var updates: root.services?.updates ?? null
    readonly property string level: root.updates?.level ?? "none"
    readonly property bool bad: ["broken", "failed", "warning"].includes(root.level)

    onUpdatesChanged: root.updates?.refresh()
    Component.onCompleted: root.updates?.refresh()

    Item {
        width: root.width
        height: Math.max(88, words.height + 24)

        NavIcon {
            id: picture

            page: root
            anchors.verticalCenter: parent.verticalCenter
            name: "update"
            size: 56

            Rectangle {
                visible: root.bad || root.level === "restart" || root.level === "session"
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                width: 20
                height: 20
                radius: 10
                color: root.bad ? (root.kit.dark ? "#ff99a4" : "#c42b1c") : (root.kit.dark ? "#fce100" : "#9d5d00")

                SettingsIcon {
                    anchors.centerIn: parent
                    size: 12
                    name: "priority_high"
                    color: root.kit.dark ? "#000000" : "#ffffff"
                }
            }
        }
        Column {
            id: words

            x: 76
            width: parent.width - x - buttons.width - 16
            anchors.verticalCenter: parent.verticalCenter
            spacing: 2

            Label {
                page: root
                width: parent.width
                font.pixelSize: 20
                font.weight: Font.DemiBold
                text: root.updates?.looking ? root.tr("Checking for updates...") : root.updates?.headline ?? ""
            }
            Label {
                page: root
                width: parent.width
                visible: text !== ""
                text: root.updates?.sentence ?? ""
                soft: true
                font.pixelSize: 12
                wrapMode: Text.Wrap
                maximumLineCount: 4
            }
            Item {
                width: Math.min(parent.width, 420)
                height: 12
                visible: Boolean(root.updates?.running || root.updates?.looking)

                Rectangle {
                    y: 8
                    width: parent.width
                    height: 1
                    color: root.kit.dark ? "#8bffffff" : "#72000000"
                }
                Rectangle {
                    y: 7
                    width: parent.width * Math.max(0.04, root.updates?.progress ?? 0)
                    height: 3
                    radius: 1.5
                    color: root.kit.accent
                }
            }
        }
        Row {
            id: buttons

            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: 8

            PushButton {
                visible: Boolean(root.updates?.needsRootCopy)
                page: root
                text: root.tr("Set up")
                onClicked: root.services.session.rootCopy()
            }
            PushButton {
                visible: root.bad && root.level !== "warning"
                page: root
                text: root.tr("Recovery")
                onClicked: root.go(1112, -1)
            }
            PushButton {
                visible: root.level === "failed" || root.level === "broken"
                page: root
                text: root.tr("Close")
                onClicked: root.updates.dismiss()
            }
            PushButton {
                visible: Boolean(root.updates?.running && !root.updates.showing)
                page: root
                text: root.tr("Show progress")
                onClicked: root.updates.showing = true
            }
            PushButton {
                visible: Boolean(root.updates?.looking && !root.updates.running)
                page: root
                text: root.tr("Stop")
                onClicked: root.updates.stopLooking()
            }
            PushButton {
                readonly property bool restart: root.level === "restart"
                readonly property bool install: !restart && (root.updates?.count ?? 0) > 0

                page: root
                primary: true
                visible: root.level !== "none" && !root.updates?.running
                enabled: install ? Boolean(root.updates?.canInstall) : !root.updates?.busy
                text: restart ? root.tr("Restart now") : install ? root.tr("Install all") : root.tr("Check for updates")
                onClicked: {
                    if (enabled)
                        restart ? root.updates.restartNow() : install ? root.updates.install() : root.updates.look();
                }
            }
        }
    }

    ErrorLabel {
        page: root
        width: root.width
        text: [root.updates?.error ?? "", root.updates?.found.errors?.system ? root.updates.explain(root.updates.found.errors.system, "") : "", root.updates?.found.trouble ?? "", ...(root.updates?.leftovers ?? [])].filter(Boolean).join("\n")
    }

    // Like the notes of a release: what has to be known before
    Repeater {
        model: root.updates?.news ?? []

        Expander {
            id: story

            required property var modelData

            page: root
            icon: modelData.hand && !modelData.read ? "priority_high" : "info"
            title: modelData.title
            sub: modelData.hand && !modelData.read ? root.tr("Read this before you install") : root.tr("News of Arch")
            value: root.updates.dayText(modelData.at)
            open: modelData.hand && !modelData.read

            Item {
                width: parent?.width ?? 0
                height: told.height + 64

                Label {
                    id: told

                    page: root
                    x: 58
                    y: 4
                    width: parent.width - 74
                    text: story.modelData.text
                    wrapMode: Text.Wrap
                    elide: Text.ElideNone
                }
                Row {
                    x: 58
                    y: told.height + 16
                    spacing: 16

                    PushButton {
                        visible: story.modelData.hand && !story.modelData.read
                        page: root
                        text: root.tr("I have read it")
                        onClicked: root.updates.readNews(story.modelData.id)
                    }
                    Link {
                        page: root
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.tr("Learn more")
                        onClicked: root.updates.openNews(story.modelData)
                    }
                }
            }
        }
    }

    Repeater {
        model: root.updates?.groups ?? []

        Expander {
            id: group

            required property var modelData

            page: root
            icon: ({ system: "monitor", aur: "build", flatpak: "apps" })[modelData.key]
            title: ({ system: root.tr("System update"), aur: root.tr("Programs from the AUR") })[modelData.key] ?? root.tr("Flatpak programs")
            sub: modelData.items.length === 1 ? modelData.items[0].name : root.tr("%1 packages").arg(modelData.items.length)
            value: modelData.key === "system" ? root.updates.sizeText(root.updates.size) : root.updates.settings[modelData.key] ? "" : root.tr("Off")
            open: modelData.key === "system" && modelData.items.length <= 8

            Repeater {
                model: group.open ? group.modelData.items : []

                InnerRow {
                    id: item

                    required property var modelData

                    page: root
                    title: modelData.name
                    sub: root.updates.versions(modelData)

                    Label {
                        page: root
                        anchors.right: parent.right
                        anchors.rightMargin: 50
                        anchors.verticalCenter: parent.verticalCenter
                        soft: true
                        text: [item.modelData.kind === "kernel" || item.modelData.kind === "driver" ? root.tr("needs a restart") : "", root.updates.sizeText(item.modelData.size ?? 0) || item.modelData.text || ""].filter(Boolean).join(" · ")
                    }
                }
            }
        }
    }

    Heading {
        page: root
        text: root.tr("More options")
    }
    ComboRow {
        page: root
        icon: "schedule"
        title: root.tr("Pause updates")
        sub: root.updates?.paused ? root.tr("Paused until %1").arg(root.updates.dayText(root.updates.settings.pausedUntil)) : ""
        value: root.updates?.paused ? 1 : 0
        choices: root.updates?.paused ? [{ text: root.tr("Resume updates"), value: 0 }, { text: root.tr("Paused"), value: 1 }] : [{ text: root.tr("Not paused"), value: 0 }, { text: root.tr("Pause for 1 week"), value: 7 }, { text: root.tr("Pause for 2 weeks"), value: 14 }]
        onPicked: value => {
            if (value !== 1)
                root.updates.pause(value);
        }
    }
    LinkRow {
        page: root
        visible: Boolean(root.services?.whatsNew?.available)
        icon: "info"
        title: root.tr("What is new")
        sub: root.tr("In this version of Muda")
        onOpened: root.services.whatsNew.show()
    }
    LinkRow {
        page: root
        icon: "history"
        title: root.tr("Update history")
        onOpened: root.go(1110, -1)
    }
    LinkRow {
        page: root
        icon: "tune"
        title: root.tr("Advanced options")
        sub: root.tr("Optional updates, active hours, other update settings")
        onOpened: root.go(1111, -1)
    }
    LinkRow {
        page: root
        icon: "shield"
        title: root.tr("Recovery")
        sub: root.tr("Restore points, uninstall the last update")
        onOpened: root.go(1112, -1)
    }
}
