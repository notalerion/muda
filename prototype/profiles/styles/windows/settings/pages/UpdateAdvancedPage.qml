// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

// Advanced options of Windows Update: what belongs to it, when, firmware, Muda, files that wait
Page {
    id: root

    readonly property var updates: root.services?.updates ?? null
    readonly property var chosen: root.updates?.settings ?? ({})
    property var device: null

    ErrorLabel {
        page: root
        width: root.width
        text: root.updates?.error ?? ""
    }

    SwitchRow {
        page: root
        icon: "build"
        title: root.tr("Receive updates for programs from the AUR")
        sub: root.updates?.tools.aur ? root.tr("With %1. Built from what other users wrote; nobody checks it").arg(root.updates.tools.aur) : root.tr("Needs paru or yay")
        enabled: Boolean(root.updates?.tools.aur)
        on: Boolean(root.updates?.tools.aur && root.chosen.aur)
        onMoved: on => root.updates.set("aur", on)
    }
    SwitchRow {
        page: root
        icon: "apps"
        title: root.tr("Receive updates for Flatpak programs")
        enabled: Boolean(root.updates?.tools.flatpak)
        on: Boolean(root.updates?.tools.flatpak && root.chosen.flatpak)
        onMoved: on => root.updates.set("flatpak", on)
    }
    ComboRow {
        page: root
        icon: "update"
        title: root.tr("Look for updates")
        sub: root.tr("Nothing of the system is installed without you")
        choices: root.updates?.everyChoices ?? []
        value: root.chosen.every ?? 0
        onPicked: value => root.updates.set("every", value)
    }
    Expander {
        page: root
        icon: "schedule"
        title: root.tr("Active hours")
        sub: root.tr("No looking, no notices, no building in these hours")
        value: root.chosen.quiet ? root.tr("%1 to %2").arg(root.updates.hourChoices[root.chosen.quietFrom].text).arg(root.updates.hourChoices[root.chosen.quietTo].text) : root.tr("Off")
        open: true

        InnerRow {
            page: root
            title: root.tr("Use active hours")

            RowSwitch {
                page: root
                anchors.right: parent.right
                anchors.rightMargin: 16
                anchors.verticalCenter: parent.verticalCenter
                on: Boolean(root.chosen.quiet)
                onMoved: on => root.updates.set("quiet", on)
            }
        }
        InnerCombo {
            page: root
            visible: Boolean(root.chosen.quiet)
            title: root.tr("Start time")
            choices: root.updates?.hourChoices ?? []
            value: root.chosen.quietFrom
            onPicked: value => root.updates.set("quietFrom", value)
        }
        InnerCombo {
            page: root
            visible: Boolean(root.chosen.quiet)
            title: root.tr("End time")
            choices: root.updates?.hourChoices ?? []
            value: root.chosen.quietTo
            onPicked: value => root.updates.set("quietTo", value)
        }
    }

    Heading {
        page: root
        text: root.tr("Additional options")
    }
    Expander {
        page: root
        icon: "memory"
        title: root.tr("Optional updates")
        sub: root.tr("Firmware. Never part of “Install all”: a power cut in the middle can break the device")
        value: root.updates?.firmware.length > 0 ? root.tr("%1 available").arg(root.updates.firmware.length) : root.tr("None")

        Repeater {
            model: root.updates?.firmware ?? []

            InnerRow {
                id: piece

                required property var modelData

                page: root
                title: modelData.name
                sub: root.updates.versions(modelData)

                PushButton {
                    page: root
                    anchors.right: parent.right
                    anchors.rightMargin: 16
                    anchors.verticalCenter: parent.verticalCenter
                    enabled: !root.updates.busy
                    text: root.tr("Install")
                    onClicked: {
                        root.device = piece.modelData;
                        sure.open();
                    }
                }
            }
        }
    }
    Expander {
        page: root
        icon: "file_check"
        title: root.tr("Settings files with a new version")
        sub: root.tr("You changed them, so an update did not replace them")
        value: root.updates?.pacnew.length > 0 ? String(root.updates.pacnew.length) : root.tr("None")

        Repeater {
            model: root.updates?.pacnew ?? []

            InnerRow {
                id: file

                required property string modelData

                page: root
                title: modelData.replace(/\.pacnew$/, "")

                PushButton {
                    page: root
                    anchors.right: parent.right
                    anchors.rightMargin: 16
                    anchors.verticalCenter: parent.verticalCenter
                    enabled: !root.updates.busy
                    text: root.tr("Compare")
                    onClicked: root.updates.showDifference(file.modelData)
                }
            }
        }
    }

    Heading {
        page: root
        text: "Muda"
    }
    ButtonRow {
        page: root
        icon: "update"
        title: root.tr("Version of the desktop")
        sub: root.updates?.mudaText ?? ""
        button: root.tr("Update")
        ready: Boolean(root.updates?.newMuda && root.updates.newMuda.signed !== "no" && !root.updates.busy)
        onPressed: root.updates.updateMuda()
    }
    Label {
        page: root
        x: 58
        width: root.width - 74
        visible: text !== ""
        topPadding: 6
        bottomPadding: 6
        soft: true
        elide: Text.ElideNone
        wrapMode: Text.Wrap
        text: (root.updates?.newMuda?.notes ?? []).slice(0, 12).map(n => "• " + n).join("\n")
    }
    SwitchRow {
        page: root
        icon: "schedule"
        title: root.tr("Install new versions by itself")
        sub: root.tr("Built and checked in the background, used after the next sign in. The one before stays")
        enabled: Boolean(root.updates?.muda.release)
        on: Boolean(root.chosen.autoMuda)
        onMoved: on => root.updates.set("autoMuda", on)
    }
    ButtonRow {
        page: root
        icon: "shield"
        title: root.tr("Check that every part loads")
        sub: root.updates?.broken === null ? root.tr("This happens by itself after each update") : root.updates?.broken?.length === 0 ? root.tr("Everything loads") : root.updates?.sentence ?? ""
        button: root.tr("Check")
        ready: Boolean(root.updates && !root.updates.busy)
        onPressed: root.updates.check()
    }

    Dialog {
        id: sure

        page: root
        title: root.tr("Install the firmware of %1?").arg(root.device?.name ?? "")
        accept: root.tr("Install")
        onAccepted: root.updates.installFirmware(root.device.id)

        Label {
            page: root
            width: parent.width
            wrapMode: Text.Wrap
            elide: Text.ElideNone
            text: [root.tr("Do not switch the computer off meanwhile."), root.device?.text ?? ""].filter(Boolean).join("\n\n")
        }
    }

    Dialog {
        id: compare

        page: root
        width: 640
        title: root.updates?.difference?.file.replace(/\.pacnew$/, "") ?? ""
        accept: root.tr("Take the new one")
        refuse: root.tr("Close")
        visible: Boolean(root.updates?.difference)
        onAccepted: root.updates.settle(root.updates.difference.file, true)
        onRefused: {
            if (root.updates?.difference)
                root.updates.difference = null;
        }

        Flickable {
            width: parent.width
            height: Math.min(320, text.height)
            contentHeight: text.height
            clip: true

            Label {
                id: text

                page: root
                width: parent.width
                font.family: "monospace"
                font.pixelSize: 12
                elide: Text.ElideNone
                wrapMode: Text.WrapAnywhere
                text: root.updates?.difference?.text || root.tr("They are the same")
            }
        }
        Link {
            page: root
            text: root.tr("Keep mine and delete the new version")
            onClicked: root.updates.settle(root.updates.difference.file, false)
        }
    }
}
