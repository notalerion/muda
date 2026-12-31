// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import qs.pieces
import qs.components
import qs.modules.nexus
import qs.modules.nexus.common

PageBase {
    id: root

    readonly property var pr: SettingsKit.services?.printers ?? null
    readonly property var list: root.pr?.printers ?? []
    property string openName: ""

    title: Tr.tr("Printers")
    isSubPage: true

    Component.onCompleted: root.pr?.watch(true)
    Component.onDestruction: root.pr?.watch(false)

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        InfoRow {
            visible: ["missing", "off"].includes(root.pr?.state)
            first: true
            last: true
            label: root.pr?.state === "missing" ? Tr.tr("Printing needs the package cups") : Tr.tr("The printing service is not running")
            subtext: root.pr?.state === "missing" ? Tr.tr("It is not installed here") : "sudo systemctl enable --now cups.socket"
            value: ""
        }

        InfoRow {
            visible: (root.pr?.error ?? "") !== ""
            first: true
            last: true
            label: Tr.tr("That did not work")
            subtext: root.pr?.error ?? ""
            value: ""
        }

        SectionHeader {
            visible: root.pr?.state === "on"
            text: Tr.tr("Your printers")
        }

        InfoRow {
            visible: root.pr?.state === "on" && root.list.length === 0
            first: true
            last: true
            label: Tr.tr("No printers yet")
            value: ""
        }

        Repeater {
            model: KeyedRows {
                objectProp: "name"
                rows: root.list
            }

            ColumnLayout {
                id: printer

                required property var modelData
                required property int index
                readonly property bool open: root.openName === printer.modelData.name

                Layout.fillWidth: true
                spacing: Tokens.spacing.extraSmall / 2

                RowButton {
                    first: printer.index === 0
                    last: printer.index === root.list.length - 1 && !printer.open
                    text: printer.modelData.title
                    subtext: [printer.modelData.default ? Tr.tr("Default") : "", ({ ready: Tr.tr("Ready"), printing: Tr.tr("Printing"), stopped: Tr.tr("Paused") })[printer.modelData.status], printer.modelData.reason].filter(Boolean).join(", ")
                    trailingIcon: printer.open ? "keyboard_arrow_up" : "keyboard_arrow_down"
                    onClicked: root.openName = printer.open ? "" : printer.modelData.name
                }

                Repeater {
                    model: KeyedRows {
                        objectProp: "text"
                        rows: !printer.open ? [] : [
                            ...printer.modelData.jobs.map(j => ({ text: Tr.tr("Cancel %1").arg(j.id), sub: `${j.user}, ${j.when}`, run: () => root.pr.cancel(j.id) })),
                            { text: Tr.tr("Print test page"), run: () => root.pr.testPage(printer.modelData.name) },
                            ...(printer.modelData.default ? [] : [{ text: Tr.tr("Set as default"), run: () => root.pr.setDefault(printer.modelData.name) }]),
                            { text: Tr.tr("Remove"), run: () => root.pr.remove(printer.modelData.name) }
                        ]
                    }

                    RowButton {
                        required property var modelData

                        text: modelData.text
                        subtext: modelData.sub ?? ""
                        disabled: Boolean(root.pr?.busy)
                        onClicked: modelData.run()
                    }
                }
            }
        }

        SectionHeader {
            visible: root.pr?.state === "on"
            text: Tr.tr("Add a printer")
        }

        RowButton {
            visible: root.pr?.state === "on"
            first: true
            icon: "search"
            text: root.pr?.finding ? Tr.tr("Searching...") : Tr.tr("Search for printers")
            subtext: Tr.tr("On this computer and in the network")
            disabled: Boolean(root.pr?.finding)
            onClicked: root.pr.find()
        }

        Repeater {
            model: root.pr?.found ?? []

            RowButton {
                required property var modelData

                icon: "add"
                text: modelData.name
                subtext: modelData.uri
                disabled: Boolean(root.pr?.busy)
                onClicked: root.pr.add(modelData.name, modelData.uri)
            }
        }

        TextFieldRow {
            visible: root.pr?.state === "on"
            last: true
            label: Tr.tr("Hostname or IP address, then Enter")
            placeholderText: "192.168.1.20"
            onEditingFinished: value => {
                if (value.trim() !== "" && !root.pr.busy)
                    root.pr.add(`Printer_${value.trim()}`, value.trim());
            }
        }
    }
}
