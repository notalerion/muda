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
    readonly property var scanner: SettingsKit.services?.scanner ?? null
    readonly property var list: root.pr?.printers ?? []
    property string openName: ""

    title: Tr.tr("Printers")
    isSubPage: true

    onOpenNameChanged: root.pr?.askChoices(root.openName)
    Component.onCompleted: root.pr?.watch(true)
    Component.onDestruction: root.pr?.watch(false)

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        InfoRow {
            visible: root.pr?.state === "missing"
            first: true
            last: true
            label: Tr.tr("Printing needs the package cups")
            subtext: Tr.tr("It is not installed here")
            value: ""
        }

        RowButton {
            visible: root.pr?.state === "off"
            first: true
            last: true
            icon: "print"
            text: Tr.tr("Turn on printing")
            subtext: Tr.tr("Printing is off on this computer")
            disabled: Boolean(root.pr?.busy)
            onClicked: root.pr.turnOn()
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
                    subtext: [printer.modelData.default ? Tr.tr("Default") : "", ({ ready: Tr.tr("Ready"), printing: Tr.tr("Printing"), stopped: Tr.tr("Paused") })[printer.modelData.status], printer.modelData.jobs.length > 0 ? Tr.tr("%1 in queue").arg(printer.modelData.jobs.length) : "", printer.modelData.reason || printer.modelData.where].filter(Boolean).join(", ")
                    trailingIcon: printer.open ? "keyboard_arrow_up" : "keyboard_arrow_down"
                    onClicked: root.openName = printer.open ? "" : printer.modelData.name
                }

                Repeater {
                    model: KeyedRows {
                        objectProp: "text"
                        rows: !printer.open ? [] : [
                            ...printer.modelData.jobs.map(j => ({ text: Tr.tr("Cancel %1").arg(j.id), sub: `${j.user}, ${SettingsKit.services.storage.size(j.size)}, ${j.when}`, run: () => root.pr.cancel(j.id) })),
                            ...(printer.modelData.status === "stopped" ? [{ text: Tr.tr("Go on"), run: () => root.pr.resume(printer.modelData.name) }] : []),
                            { text: Tr.tr("Print test page"), run: () => root.pr.testPage(printer.modelData.name) },
                            ...(printer.modelData.default ? [] : [{ text: Tr.tr("Set as default"), run: () => root.pr.setDefault(printer.modelData.name) }])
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

                Repeater {
                    model: KeyedRows {
                        objectProp: "way"
                        rows: printer.open ? root.pr.choiceRows(printer.modelData.name) : []
                    }

                    ChoiceRow {
                        id: way

                        required property var modelData

                        label: way.modelData.title
                        choices: way.modelData.items
                        value: way.modelData.value
                        onPicked: value => root.pr.choose(printer.modelData.name, way.modelData.way, value)
                    }
                }

                ConfirmRow {
                    visible: printer.open
                    action: Tr.tr("Remove")
                    question: Tr.tr("Press again to remove this printer")
                    about: printer.open
                    disabled: Boolean(root.pr?.busy)
                    onConfirmed: root.pr.remove(printer.modelData.name)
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

        InfoRow {
            visible: root.pr?.state === "on" && (root.pr?.sentence ?? "") !== ""
            label: root.pr?.mayCallHome ? Tr.tr("Not looked for in the network") : Tr.tr("Nothing found")
            subtext: root.pr?.sentence ?? ""
            value: ""
        }

        RowButton {
            visible: root.pr?.state === "on" && Boolean(root.pr?.mayCallHome)
            icon: "lan"
            text: Tr.tr("This is my home network")
            disabled: Boolean(root.pr?.busy) || Boolean(root.pr?.security.busy)
            onClicked: root.pr.callHome()
        }

        Repeater {
            model: root.pr?.found ?? []

            RowButton {
                required property var modelData

                icon: "add"
                text: modelData.name
                subtext: modelData.where
                disabled: Boolean(root.pr?.busy)
                onClicked: root.pr.add(modelData.name, modelData.uri)
            }
        }

        TextFieldRow {
            id: called

            visible: root.pr?.state === "on"
            label: Tr.tr("Printer name")
            subtext: Tr.tr("Empty: it is called after its address")
        }

        TextFieldRow {
            visible: root.pr?.state === "on"
            last: true
            label: Tr.tr("Hostname or IP address, then Enter")
            placeholderText: "192.168.1.20"
            onEditingFinished: value => {
                if (value.trim() !== "" && !root.pr.busy)
                    root.pr.add(called.text.trim() || `Printer_${value.trim()}`, value.trim());
            }
        }

        SectionHeader {
            visible: root.scanner !== null
            text: Tr.tr("Scanner")
        }

        RowButton {
            visible: root.scanner !== null
            first: true
            last: true
            icon: "print"
            text: root.scanner?.step === "asking" ? Tr.tr("Install and scan") : Tr.tr("Scan a page")
            subtext: root.scanner?.sentence ?? ""
            disabled: Boolean(root.scanner?.busy)
            onClicked: root.scanner.press()
        }
    }
}
