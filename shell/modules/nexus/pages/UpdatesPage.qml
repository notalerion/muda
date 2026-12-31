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

// Am I up to date, what will happen, and can I go back
PageBase {
    id: root

    readonly property var updates: SettingsKit.services?.updates ?? null
    readonly property string level: root.updates?.level ?? "none"
    readonly property bool bad: ["broken", "failed", "warning"].includes(root.level)

    title: Tr.tr("Updates")
    Component.onCompleted: root.updates?.refresh()

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        ConnectedRect {
            first: true
            last: true
            Layout.fillWidth: true
            implicitHeight: hero.implicitHeight + Tokens.padding.largeIncreased * 2

            ColumnLayout {
                id: hero

                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: Tokens.padding.largeIncreased
                spacing: Tokens.spacing.medium

                RowLayout {
                    Layout.fillWidth: true
                    spacing: Tokens.spacing.large

                    MaterialIcon {
                        text: ({ working: "sync", building: "sync", broken: "error", failed: "error", restart: "restart_alt", session: "logout", warning: "warning", waiting: "download", fine: "verified" })[root.level] ?? "update"
                        color: root.bad ? Colours.palette.error : Colours.palette.primary
                        fontStyle: Tokens.font.icon.extraLarge
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 0

                        StyledText {
                            Layout.fillWidth: true
                            text: root.updates?.looking ? Tr.tr("Checking for updates...") : root.updates?.headline ?? ""
                            font: Tokens.font.title.large
                            wrapMode: Text.WordWrap
                        }

                        StyledText {
                            Layout.fillWidth: true
                            visible: text !== ""
                            text: root.updates?.sentence ?? ""
                            color: Colours.palette.onSurfaceVariant
                            wrapMode: Text.WordWrap
                            textFormat: Text.PlainText
                        }
                    }
                }

                StyledProgressBar {
                    Layout.fillWidth: true
                    visible: root.updates?.progress > 0
                    value: root.updates?.progress ?? 0
                }

                Flow {
                    Layout.fillWidth: true
                    visible: !root.updates?.running || !root.updates.showing
                    spacing: Tokens.spacing.small

                    TextButton {
                        visible: Boolean(root.updates?.running)
                        type: TextButton.Tonal
                        text: Tr.tr("Show progress")
                        onClicked: root.updates.showing = true
                    }

                    TextButton {
                        visible: (root.updates?.count ?? 0) > 0 && !root.updates.running && root.level !== "restart"
                        type: TextButton.Filled
                        enabled: Boolean(root.updates?.canInstall)
                        opacity: enabled ? 1 : 0.5
                        text: Tr.tr("Update everything")
                        onClicked: root.updates.install()
                    }

                    TextButton {
                        visible: root.level === "restart"
                        type: TextButton.Filled
                        text: Tr.tr("Restart now")
                        onClicked: root.updates.restartNow()
                    }

                    TextButton {
                        visible: root.level === "broken" || root.level === "failed"
                        type: TextButton.Tonal
                        text: Tr.tr("Ways back")
                        onClicked: root.nState.openSubPage(1)
                    }

                    TextButton {
                        visible: root.level === "broken" || root.level === "failed"
                        type: TextButton.Text
                        text: Tr.tr("Close")
                        onClicked: root.updates.dismiss()
                    }

                    TextButton {
                        visible: Boolean(root.updates?.looking && !root.updates.running)
                        type: TextButton.Tonal
                        text: Tr.tr("Stop")
                        onClicked: root.updates.stopLooking()
                    }

                    TextButton {
                        visible: root.level !== "none" && !root.updates?.running && !root.updates?.looking
                        type: TextButton.Tonal
                        enabled: !root.updates?.busy
                        opacity: enabled ? 1 : 0.5
                        text: Tr.tr("Check now")
                        onClicked: root.updates.look()
                    }
                }
            }
        }

        NoteText {
            bad: true
            text: [root.updates?.error ?? "", root.updates?.found.errors?.system ? root.updates.explain(root.updates.found.errors.system, "") : "", root.updates?.found.trouble ?? "", ...(root.updates?.leftovers ?? [])].filter(Boolean).join("\n")
        }

        SectionHeader {
            visible: (root.updates?.news.length ?? 0) > 0
            text: Tr.tr("News of Arch since the last update")
        }

        Repeater {
            model: root.updates?.news ?? []

            ConnectedRect {
                id: item

                required property var modelData
                required property int index
                property bool open: modelData.hand && !modelData.read

                first: index === 0
                last: index === root.updates.news.length - 1
                Layout.fillWidth: true
                implicitHeight: story.implicitHeight + Tokens.padding.medium * 2
                clip: true

                StateLayer {
                    onClicked: item.open = !item.open
                }

                ColumnLayout {
                    id: story

                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.margins: Tokens.padding.largeIncreased
                    spacing: Tokens.spacing.small

                    RowLayout {
                        spacing: Tokens.spacing.medium

                        MaterialIcon {
                            text: item.modelData.hand ? "front_hand" : "article"
                            color: item.modelData.hand && !item.modelData.read ? Colours.palette.error : Colours.palette.onSurfaceVariant
                            fontStyle: Tokens.font.icon.medium
                        }

                        StyledText {
                            Layout.fillWidth: true
                            text: item.modelData.title
                            textFormat: Text.PlainText
                            wrapMode: Text.WordWrap
                            font: Tokens.font.body.small
                        }

                        StyledText {
                            text: root.updates.dayText(item.modelData.at)
                            color: Colours.palette.onSurfaceVariant
                            font: Tokens.font.label.small
                        }
                    }

                    StyledText {
                        Layout.fillWidth: true
                        visible: item.open
                        text: item.modelData.text
                        textFormat: Text.PlainText
                        wrapMode: Text.Wrap
                        color: Colours.palette.onSurfaceVariant
                    }

                    Row {
                        visible: item.open
                        spacing: Tokens.spacing.small

                        TextButton {
                            visible: item.modelData.hand && !item.modelData.read
                            type: TextButton.Tonal
                            text: Tr.tr("I have read it")
                            onClicked: {
                                item.open = false;
                                root.updates.readNews(item.modelData.id);
                            }
                        }

                        TextButton {
                            type: TextButton.Text
                            text: Tr.tr("Open the page")
                            onClicked: root.updates.openNews(item.modelData)
                        }
                    }
                }
            }
        }

        Repeater {
            model: root.updates?.groups ?? []

            ColumnLayout {
                id: group

                required property var modelData
                property bool whole: modelData.items.length <= 6

                Layout.fillWidth: true
                spacing: Tokens.spacing.extraSmall / 2

                SectionHeader {
                    text: `${group.modelData.title} (${group.modelData.items.length})`
                }

                Repeater {
                    model: group.whole ? group.modelData.items : group.modelData.items.slice(0, 5)

                    InfoRow {
                        required property var modelData
                        required property int index

                        first: index === 0
                        last: group.whole && index === group.modelData.items.length - 1
                        icon: ({ kernel: "restart_alt", driver: "memory", desktop: "desktop_windows" })[modelData.kind] ?? "deployed_code"
                        label: modelData.name
                        subtext: root.updates.versions(modelData)
                        value: modelData.size ? root.updates.sizeText(modelData.size) : modelData.text ?? ""
                    }
                }

                RowButton {
                    visible: !group.whole
                    last: true
                    icon: "expand_more"
                    text: Tr.tr("Show all %1").arg(group.modelData.items.length)
                    onClicked: group.whole = true
                }
            }
        }

        NoteText {
            text: (root.updates?.found.ignored?.length ?? 0) > 0 ? Tr.tr("Left out by your pacman.conf: %1").arg(root.updates.found.ignored.join(", ")) : ""
        }

        SectionHeader {
            visible: (root.updates?.firmware.length ?? 0) > 0
            text: Tr.tr("Firmware")
        }

        Repeater {
            model: root.updates?.firmware ?? []

            ConfirmRow {
                required property var modelData
                required property int index

                first: index === 0
                last: index === root.updates.firmware.length - 1
                icon: "developer_board"
                iconLabel.color: Colours.palette.onSurfaceVariant
                action: `${modelData.name}: ${root.updates.versions(modelData)}`
                question: Tr.tr("Press again. Do not switch the computer off meanwhile")
                subtext: modelData.text.split("\n")[0] || Tr.tr("Not part of the big button: a power cut in the middle can break the device")
                disabled: root.updates.busy
                onConfirmed: root.updates.installFirmware(modelData.id)
            }
        }

        SectionHeader {
            text: Tr.tr("Muda")
        }

        RowButton {
            first: true
            icon: "auto_awesome"
            text: root.updates?.newMuda ? Tr.tr("Update Muda") : Tr.tr("Muda")
            subtext: root.updates?.mudaText ?? ""
            disabled: !root.updates?.newMuda || root.updates.newMuda.signed === "no" || root.updates.busy
            onClicked: root.updates.updateMuda()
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
            text: Tr.tr("Install new versions of Muda by itself")
            subtext: Tr.tr("Built and checked in the background, used after the next sign in. The one before stays")
            checked: Boolean(root.updates?.settings.autoMuda)
            onToggled: root.updates.set("autoMuda", checked)
        }

        RowButton {
            last: true
            icon: "checklist"
            text: Tr.tr("Check that every part loads")
            subtext: root.updates?.broken === null ? Tr.tr("This happens by itself after each update") : root.updates?.broken?.length === 0 ? Tr.tr("Everything loads") : root.updates?.sentence ?? ""
            disabled: Boolean(root.updates?.busy)
            onClicked: root.updates.check()
        }

        SectionHeader {
            text: Tr.tr("When")
        }

        ChoiceRow {
            first: true
            label: Tr.tr("Look for updates")
            subtext: Tr.tr("Nothing of the system is installed without you")
            choices: root.updates?.everyChoices ?? []
            value: root.updates?.settings.every ?? 0
            onPicked: value => root.updates.set("every", value)
        }

        ToggleRow {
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

        ToggleRow {
            last: true
            text: Tr.tr("Pause for a week")
            subtext: root.updates?.paused ? Tr.tr("Until %1").arg(root.updates.dayText(root.updates.settings.pausedUntil)) : ""
            checked: Boolean(root.updates?.paused)
            onToggled: root.updates.pause(checked ? 7 : 0)
        }

        SectionHeader {
            text: Tr.tr("What belongs to it")
        }

        ToggleRow {
            first: true
            enabled: Boolean(root.updates?.tools.aur)
            text: Tr.tr("Programs from the AUR")
            subtext: root.updates?.tools.aur ? Tr.tr("With %1. Built from what other users wrote; nobody checks it").arg(root.updates.tools.aur) : Tr.tr("Needs paru or yay")
            checked: Boolean(root.updates?.tools.aur && root.updates.settings.aur)
            onToggled: root.updates.set("aur", checked)
        }

        ToggleRow {
            enabled: Boolean(root.updates?.tools.flatpak)
            text: Tr.tr("Flatpak programs")
            checked: Boolean(root.updates?.tools.flatpak && root.updates.settings.flatpak)
            onToggled: root.updates.set("flatpak", checked)
        }

        NavRow {
            icon: "settings_backup_restore"
            text: Tr.tr("Restore points and ways back")
            subtext: root.updates?.waysText ?? ""
            onClicked: root.nState.openSubPage(1)
        }

        NavRow {
            icon: "difference"
            text: Tr.tr("Settings files with a new version")
            subtext: root.updates?.pacnew.length > 0 ? Tr.tr("%1 wait for you to choose").arg(root.updates.pacnew.length) : Tr.tr("None")
            onClicked: root.nState.openSubPage(2)
        }

        NavRow {
            last: true
            icon: "history"
            text: Tr.tr("Update history")
            subtext: root.updates?.last > 0 ? root.updates.dayText(root.updates.last) : ""
            onClicked: root.nState.openSubPage(3)
        }
    }
}
