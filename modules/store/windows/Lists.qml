// SPDX-License-Identifier: GPL-3.0-or-later
// Library, downloads and "My apps": a title with its buttons, and rows
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls.Basic
import Quickshell
import "kit" as Kit
import "parts" as Parts

Item {
    id: root

    property var ui: null
    readonly property var model: ui.model
    readonly property string page: model.page
    readonly property int side: width >= 700 ? 28 : 16

    Item {
        id: head

        x: root.side
        width: parent.width - 2 * root.side
        height: about.visible ? about.y + about.height + 18 : 74

        Kit.Words {
            y: 18
            width: Math.max(0, buttons.x - 12)
            ui: root.ui
            size: 24
            strong: true
            text: root.model.title
        }

        Row {
            id: buttons

            anchors.right: parent.right
            y: 18
            spacing: 8

            Parts.PushButton {
                id: sorter

                visible: root.page === "library" && root.width >= 560
                ui: root.ui
                text: ({ name: root.model.tr("Sort by: Name"), at: root.model.tr("Sort by: Newest"), size: root.model.tr("Sort by: Size") })[root.model.order]
                onClicked: root.ui.menuAt(sorter, 0, height + 4, [["name", root.model.tr("Name")], ["at", root.model.tr("Newest")], ["size", root.model.tr("Size")]].map(o => ({
                                text: o[1], checked: root.model.order === o[0], act: () => root.model.order = o[0]
                            })))
            }

            Repeater {
                model: ScriptModel {
                    values: root.model.deeds
                }

                Parts.PushButton {
                    required property string modelData
                    readonly property var deed: root.model.deed(modelData)

                    enabled: deed.enabled
                    ui: root.ui
                    accent: deed.main
                    text: deed.text
                    onClicked: deed.run()
                }
            }
        }

        Kit.Words {
            id: about

            visible: root.page === "mine"
            y: 58
            width: parent.width
            ui: root.ui
            size: 14
            wrapMode: Text.Wrap
            color: root.ui.dim
            text: root.model.mineFile ? root.model.tr("What is in %1. Ticked programs are installed one after the other.").arg(root.model.mineFile.split("/").pop()) : root.model.tr("Write the programs of this computer into a file and open it on another one, to have the same there.")
        }

        // All, or only those with an update
        Row {
            visible: root.page === "library"
            y: 62
            spacing: 8

            Repeater {
                model: [[false, root.model.tr("All")], [true, root.model.updates.length ? root.model.tr("Updates (%1)").arg(root.model.updates.length) : root.model.tr("Updates")]]

                Rectangle {
                    id: chip

                    required property var modelData
                    readonly property bool on: root.model.onlyUpdates === modelData[0]

                    width: chipWords.implicitWidth + 28
                    height: 30
                    radius: 15
                    color: on ? root.ui.accentColor : chipMouse.containsMouse ? root.ui.controlHover : root.ui.control
                    border.width: on ? 0 : 1
                    border.color: root.ui.controlStroke
                    activeFocusOnTab: true
                    Accessible.role: Accessible.RadioButton
                    Accessible.name: modelData[1]
                    Accessible.checked: on
                    Accessible.onPressAction: root.model.onlyUpdates = modelData[0]
                    Keys.onSpacePressed: root.model.onlyUpdates = modelData[0]
                    Keys.onReturnPressed: root.model.onlyUpdates = modelData[0]

                    Rectangle {
                        visible: chip.activeFocus
                        anchors.fill: parent
                        anchors.margins: -3
                        radius: 18
                        color: "transparent"
                        border.width: 2
                        border.color: root.ui.text
                    }

                    Kit.Words {
                        id: chipWords

                        anchors.centerIn: parent
                        ui: root.ui
                        size: 14
                        color: chip.on ? root.ui.accentInk : root.ui.text
                        text: chip.modelData[1]
                    }

                    MouseArea {
                        id: chipMouse

                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: root.model.onlyUpdates = chip.modelData[0]
                    }
                }
            }
        }
    }

    ListView {
        id: list

        x: root.side
        y: head.height + (root.page === "library" ? 34 : 0)
        width: parent.width - 2 * root.side
        height: parent.height - y
        clip: true
        spacing: 4
        bottomMargin: 20
        boundsBehavior: Flickable.StopAtBounds
        model: ScriptModel {
            values: root.model.listed
        }
        delegate: root.page === "library" ? program : root.page === "downloads" ? job : entry
        ScrollBar.vertical: Kit.Bar {
            parent: root
            anchors.right: parent.right
            y: list.y
            height: list.height
            ui: root.ui
        }
        footer: Column {
            width: list.width
            visible: root.page === "mine" && root.model.mineAlone.length > 0
            height: visible ? implicitHeight : 0
            spacing: 4

            Kit.Words {
                width: parent.width
                topPadding: 24
                bottomPadding: 6
                ui: root.ui
                size: 14
                strong: true
                wrapMode: Text.Wrap
                text: root.model.aloneText
                Accessible.role: Accessible.Heading
            }

            Repeater {
                model: root.page === "mine" ? root.model.mineAlone : []

                Line {
                    id: alone

                    required property var modelData

                    width: list.width
                    height: 52
                    ui: root.ui
                    icon: modelData.icon
                    title: modelData.name
                    words: root.model.tr("Look at its build file first")
                    onUsed: root.model.visit("app", modelData.id)

                    Parts.PushButton {
                        ui: root.ui
                        text: root.model.tr("See details")
                        onClicked: root.model.visit("app", alone.modelData.id)
                    }
                }
            }
        }
    }

    Component {
        id: program

        Line {
            id: row

            required property var modelData
            readonly property var card: root.model.appById[modelData] ?? null
            readonly property var own: root.model.installedById[modelData] ?? null

            width: ListView.view?.width ?? 0
            ui: root.ui
            icon: card?.icon ?? ""
            title: card?.name ?? ""
            words: [own?.newVersion ? root.model.tr("%1, new: %2").arg(own.version).arg(own.newVersion) : own?.version ?? "", root.model.sizeText(own?.size ?? 0), root.model.sourceText(modelData)].filter(w => w).join("  ·  ")
            onUsed: root.model.visit("app", modelData)

            Get {
                anchors.verticalCenter: parent.verticalCenter
                implicitHeight: 32
                ui: root.ui
                ident: row.modelData
            }

            Parts.PushButton {
                id: more

                ui: root.ui
                flat: true
                bare: true
                glyph: "more"
                text: root.model.tr("More")
                onClicked: {
                    const id = row.modelData, model = root.model;
                    root.ui.menuAt(more, width - 200, height + 4, [
                        { text: model.tr("Open"), off: !model.canOpen(id), act: () => model.launch(id) },
                        { text: model.tr("Show in the store"), act: () => model.visit("app", id) },
                        null,
                        { text: model.tr("Remove"), off: !model.canRemove(id), act: () => { if (model.canRemove(id)) model.remove(id); } }
                    ]);
                }
            }
        }
    }

    Component {
        id: job

        Line {
            id: work

            required property var modelData
            readonly property var row: root.model.row(modelData)

            width: ListView.view?.width ?? 0
            ui: root.ui
            icon: row.app ? row.icon : Qt.resolvedUrl("icons/store.svg")
            title: row.title
            words: row.under
            wordsColor: row.wrong ? root.ui.bad : root.ui.dim
            usable: row.usable
            onUsed: root.model.useRow(modelData)

            Parts.Runner {
                visible: work.row.working
                anchors.verticalCenter: parent.verticalCenter
                width: Math.max(60, Math.min(260, work.width * 0.28))
                ui: root.ui
                value: work.row.part
            }
            Kit.Words {
                visible: work.row.working && work.row.part >= 0
                anchors.verticalCenter: parent.verticalCenter
                width: 34
                horizontalAlignment: Text.AlignRight
                ui: root.ui
                text: `${Math.round(work.row.part * 100)}%`
            }
            Parts.PushButton {
                visible: work.row.detail !== ""
                ui: root.ui
                flat: true
                text: root.model.tr("Show details")
                onClicked: root.ui.details = work.row.detail
            }
            Parts.PushButton {
                readonly property bool stops: work.row.way === "cancel"

                visible: work.row.way !== ""
                ui: root.ui
                flat: stops
                bare: stops
                glyph: stops ? "dismiss" : ""
                glyphSize: 12
                text: stops ? root.model.tr("Cancel") : root.model.tr("Try again")
                onClicked: root.model.pressWay(work.modelData)
            }
            Glyph {
                visible: work.row.done
                anchors.verticalCenter: parent.verticalCenter
                ui: root.ui
                name: "check"
                color: root.ui.good
            }
        }
    }

    Component {
        id: entry

        Line {
            id: one

            required property var modelData
            readonly property var row: root.model.row(modelData)

            width: ListView.view?.width ?? 0
            height: 52
            ui: root.ui
            icon: row.icon
            title: row.title
            lit: row.usable
            usable: lit
            words: row.under
            onUsed: root.model.useRow(modelData)
            lead: Tick {
                enabled: one.lit
                activeFocusOnTab: false
                ui: root.ui
                on: one.row.picked
                onToggled: root.model.useRow(one.modelData)
            }
        }
    }

    Nothing {
        visible: list.count === 0 && text !== ""
        anchors.horizontalCenter: parent.horizontalCenter
        y: Math.max(160, parent.height * 0.32)
        ui: root.ui
        glyph: root.page
        text: root.model.emptyText
    }
}
