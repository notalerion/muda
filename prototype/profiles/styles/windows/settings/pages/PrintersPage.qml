// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import qs.pieces

// Printers & scanners: set up, queue, default, test page
Page {
    id: root

    readonly property var pr: root.services?.printers ?? null
    readonly property var list: root.pr?.printers ?? []
    property string openName: ""
    property bool adding: false
    property bool byHand: false

    Component.onCompleted: root.pr?.watch(true)
    Component.onDestruction: root.pr?.watch(false)

    function status(p: var): string {
        const words = ({ ready: root.tr("Ready"), printing: root.tr("Printing"), stopped: root.tr("Paused") })[p.status];
        return [p.default ? root.tr("Default") : "", words, p.jobs.length > 0 ? root.tr("%1 in queue").arg(p.jobs.length) : ""].filter(Boolean).join("  |  ");
    }

    Card {
        page: root
        visible: root.pr?.state === "missing" || root.pr?.state === "off"

        Label {
            page: root
            width: parent.width
            wrapMode: Text.Wrap
            text: root.pr?.state === "missing" ? root.tr("Printing needs the package cups, which is not installed here.") : root.tr("The printing service is not running. This command starts it now and with the computer:")
        }
        Label {
            y: 44
            page: root
            visible: root.pr?.state === "off"
            text: "sudo systemctl enable --now cups.socket"
            font.family: "monospace"
            soft: true
        }
        PushButton {
            y: 36
            anchors.right: parent.right
            page: root
            visible: root.pr?.state === "off"
            text: root.tr("Try again")
            onClicked: root.pr.refresh()
        }
    }

    LinkRow {
        page: root
        arrow: false
        visible: root.pr?.state === "on"
        icon: "printer"
        title: root.tr("Add a printer or scanner")
        onOpened: add.clicked()

        PushButton {
            id: add

            anchors.right: parent.right
            anchors.rightMargin: 16
            anchors.verticalCenter: parent.verticalCenter
            page: root
            primary: !root.adding
            enabled: !root.pr?.finding
            text: root.adding ? root.tr("Refresh") : root.tr("Add device")
            onClicked: {
                root.adding = true;
                root.pr.find();
            }
        }
    }

    Label {
        page: root
        visible: root.adding && (Boolean(root.pr?.finding) || root.pr?.found.length === 0)
        topPadding: 8
        bottomPadding: 8
        soft: true
        text: root.pr?.finding ? root.tr("Searching for printers and scanners...") : root.tr("No new printers found. Is it on and in the same network?")
    }

    Repeater {
        model: root.adding ? (root.pr?.found ?? []) : []

        LinkRow {
            id: around

            required property var modelData

            page: root
            arrow: false
            icon: "printer"
            title: around.modelData.name
            sub: around.modelData.uri

            PushButton {
                anchors.right: parent.right
                anchors.rightMargin: 16
                anchors.verticalCenter: parent.verticalCenter
                page: root
                enabled: !root.pr?.busy
                text: root.tr("Add device")
                onClicked: root.pr.add(around.modelData.name, around.modelData.uri)
            }
        }
    }

    LinkRow {
        page: root
        visible: root.adding
        arrow: false
        title: root.tr("The printer that I want isn't listed")
        onOpened: root.byHand = true

        Link {
            anchors.right: parent.right
            anchors.rightMargin: 16
            anchors.verticalCenter: parent.verticalCenter
            page: root
            text: root.tr("Add manually")
            onClicked: root.byHand = true
        }
    }

    Dialog {
        id: manual

        page: root
        visible: root.byHand
        title: root.tr("Add a printer")
        accept: root.tr("Add")
        ready: name.text.trim() !== "" && address.text.trim() !== ""
        onAccepted: root.pr.add(name.text.trim(), address.text.trim())
        onClosed: root.byHand = false

        Field {
            id: name

            page: root
            label: root.tr("Printer name")
        }
        Field {
            id: address

            page: root
            label: root.tr("Hostname or IP address")
            hint: "192.168.1.20"
        }
    }

    ErrorLabel {
        page: root
        text: root.pr?.error ?? ""
    }

    Heading {
        page: root
        visible: root.list.length > 0
        text: root.tr("Printers & scanners")
    }

    Repeater {
        model: KeyedRows {
            objectProp: "name"
            rows: root.list
        }

        Expander {
            id: printer

            required property var modelData

            page: root
            icon: "printer"
            title: printer.modelData.title
            sub: printer.modelData.reason || printer.modelData.where
            value: root.status(printer.modelData)
            open: root.openName === printer.modelData.name
            onOpenChanged: {
                if (open)
                    root.openName = modelData.name;
                else if (root.openName === modelData.name)
                    root.openName = "";
            }

            InnerRow {
                page: root
                title: root.tr("Print queue")
                sub: printer.modelData.jobs.length === 0 ? root.tr("Nothing is waiting") : ""
            }
            Repeater {
                model: KeyedRows {
                    objectProp: "id"
                    rows: printer.modelData.jobs
                }

                InnerRow {
                    id: job

                    required property var modelData

                    page: root
                    title: `${job.modelData.id}  -  ${job.modelData.user}`
                    sub: `${root.services.storage.size(job.modelData.size)}  -  ${job.modelData.when}`

                    PushButton {
                        anchors.right: parent.right
                        anchors.rightMargin: 16
                        anchors.verticalCenter: parent.verticalCenter
                        page: root
                        enabled: !root.pr?.busy
                        text: root.tr("Cancel")
                        onClicked: root.pr.cancel(job.modelData.id)
                    }
                }
            }
            Item {
                width: parent.width
                height: 64

                Row {
                    anchors.right: parent.right
                    anchors.rightMargin: 16
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 8

                    PushButton {
                        page: root
                        enabled: !root.pr?.busy
                        text: root.tr("Print test page")
                        onClicked: root.pr.testPage(printer.modelData.name)
                    }
                    PushButton {
                        page: root
                        enabled: !root.pr?.busy && !printer.modelData.default
                        text: root.tr("Set as default")
                        onClicked: root.pr.setDefault(printer.modelData.name)
                    }
                    PushButton {
                        page: root
                        enabled: !root.pr?.busy
                        text: root.tr("Remove")
                        onClicked: {
                            gone.name = printer.modelData.name;
                            gone.open();
                        }
                    }
                }
            }
        }
    }

    Dialog {
        id: gone

        property string name: ""

        page: root
        title: root.tr("Remove this printer?")
        accept: root.tr("Remove")
        onAccepted: root.pr.remove(gone.name)

        Label {
            page: root
            text: gone.name
            soft: true
        }
    }
}
