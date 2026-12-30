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
    property string only: ""                // library: "" all, "updates"
    property string order: "name"           // name | at | size

    function byId(list: var): var {
        const all = {};
        for (const one of list)
            all[one.id] = one;
        return all;
    }

    readonly property var library: {
        const byName = (a, b) => (model.appById[a.id]?.name ?? "").localeCompare(model.appById[b.id]?.name ?? "");
        const list = model.installed.filter(a => root.only === "" || model.appById[a.id]?.state === "update");
        return list.slice().sort((a, b) => (order === "at" ? b.at - a.at : order === "size" ? b.size - a.size : 0) || byName(a, b)).map(a => a.id);
    }
    readonly property var ids: page === "library" ? library : (page === "downloads" ? model.jobs : model.mine).map(e => e.id)
    readonly property var installedById: byId(model.installed)
    readonly property var jobById: byId(model.jobs)
    readonly property var mineById: byId(model.mine)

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
            text: root.page === "library" ? root.model.tr("Library") : root.page === "downloads" ? root.model.tr("Downloads") : root.model.tr("My apps")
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
                text: ({ name: root.model.tr("Sort by: Name"), at: root.model.tr("Sort by: Newest"), size: root.model.tr("Sort by: Size") })[root.order]
                onClicked: root.ui.menuAt(sorter, 0, height + 4, [["name", root.model.tr("Name")], ["at", root.model.tr("Newest")], ["size", root.model.tr("Size")]].map(o => ({
                                text: o[1], checked: root.order === o[0], act: () => root.order = o[0]
                            })))
            }
            Parts.PushButton {
                visible: root.page === "library" && root.model.updatesCount > 0
                enabled: !root.model.asked["*"] && !root.model.jobs.some(j => j.verb === "updateAll" && root.model.isActive(j))
                ui: root.ui
                accent: true
                text: root.model.tr("Update all")
                onClicked: root.model.updateAll()
            }
            Parts.PushButton {
                visible: root.page === "downloads" && root.model.jobs.some(j => !root.model.isActive(j))
                ui: root.ui
                text: root.model.tr("Clear the list")
                onClicked: root.model.clearJobs()
            }
            Parts.PushButton {
                visible: root.page === "mine"
                ui: root.ui
                text: root.model.mineFile ? root.model.tr("This computer") : root.model.tr("Open a list...")
                onClicked: root.model.mineFile ? root.model.loadMine() : root.model.openList()
            }
            Parts.PushButton {
                visible: root.page === "mine"
                enabled: root.model.pickedCount > 0
                ui: root.ui
                accent: true
                text: root.model.mineFile ? root.model.tr("Install %1").arg(root.model.pickedCount) : root.model.tr("Save the list...")
                onClicked: root.model.mineFile ? root.model.installPicked() : root.model.saveList()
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
                model: [["", root.model.tr("All")], ["updates", root.model.updates.length ? root.model.tr("Updates (%1)").arg(root.model.updates.length) : root.model.tr("Updates")]]

                Rectangle {
                    id: chip

                    required property var modelData
                    readonly property bool on: root.only === modelData[0]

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
                    Accessible.onPressAction: root.only = modelData[0]
                    Keys.onSpacePressed: root.only = modelData[0]
                    Keys.onReturnPressed: root.only = modelData[0]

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
                        onClicked: root.only = chip.modelData[0]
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
            values: root.ids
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
            readonly property var own: root.installedById[modelData] ?? null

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
                app: row.modelData
            }

            Parts.PushButton {
                id: more

                ui: root.ui
                flat: true
                bare: true
                glyph: "more"
                text: root.model.tr("More")
                onClicked: root.ui.menuAt(more, width - 200, height + 4, [
                    { text: root.model.tr("Open"), off: !row.own?.open, act: () => root.model.launch(row.modelData) },
                    { text: root.model.tr("Show in the store"), act: () => root.model.visit("app", row.modelData) },
                    null,
                    { text: root.model.tr("Remove"), off: row.own?.keep === true || root.model.jobByApp[row.modelData] !== undefined, act: () => root.model.remove(row.modelData) }
                ])
            }
        }
    }

    Component {
        id: job

        Line {
            id: work

            required property var modelData
            readonly property var j: root.jobById[modelData] ?? null
            readonly property bool going: j !== null && root.model.isActive(j)
            readonly property bool wrong: j?.state === "failed"

            width: ListView.view?.width ?? 0
            ui: root.ui
            icon: j?.verb === "updateAll" ? Qt.resolvedUrl("icons/store.svg") : j?.icon ?? ""
            title: j?.name ?? ""
            words: j?.text ?? ""
            wordsColor: wrong ? root.ui.bad : root.ui.dim
            usable: (j?.app ?? "") !== ""
            onUsed: root.model.visit("app", j.app)

            Bar {
                visible: work.j?.state === "working"
                anchors.verticalCenter: parent.verticalCenter
                width: Math.max(60, Math.min(260, work.width * 0.28))
                ui: root.ui
                value: work.j?.progress ?? -1
            }
            Kit.Words {
                visible: work.j?.state === "working" && work.j.progress >= 0
                anchors.verticalCenter: parent.verticalCenter
                width: 34
                horizontalAlignment: Text.AlignRight
                ui: root.ui
                text: `${Math.round((work.j?.progress ?? 0) * 100)}%`
            }
            Parts.PushButton {
                visible: work.going
                enabled: work.j?.cancel ?? false
                ui: root.ui
                flat: true
                bare: true
                glyph: "dismiss"
                glyphSize: 12
                text: root.model.tr("Cancel")
                onClicked: root.model.cancel(work.j.id)
            }
            Parts.PushButton {
                visible: work.wrong && work.j.detail !== ""
                ui: root.ui
                flat: true
                text: root.model.tr("Show details")
                onClicked: root.ui.details = work.j.detail
            }
            Parts.PushButton {
                visible: work.wrong || work.j?.state === "cancelled"
                ui: root.ui
                text: root.model.tr("Try again")
                onClicked: root.model.again(work.j)
            }
            Glyph {
                visible: work.j?.state === "done"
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
            readonly property var e: root.mineById[modelData] ?? null

            width: ListView.view?.width ?? 0
            height: 52
            ui: root.ui
            icon: e?.icon ?? ""
            title: e?.name ?? ""
            lit: e?.usable ?? false
            usable: lit
            words: !e ? "" : e.source === "other" ? root.model.tr("Put there by hand: only its name is written down") : root.model.mineFile && e.state === "installed" ? root.model.tr("Already here") : e.state === "missing" ? root.model.tr("No longer offered") : root.model.sourceName(e.source)
            onUsed: root.model.pick(modelData, !e.picked)
            lead: Tick {
                enabled: one.lit
                activeFocusOnTab: false
                ui: root.ui
                on: one.e?.picked ?? false
                onToggled: root.model.pick(one.modelData, !one.e.picked)
            }
        }
    }

    Nothing {
        readonly property bool loading: root.page === "library" && !root.model.libraryReady || root.page === "mine" && !root.model.mineReady

        visible: root.ids.length === 0 && !loading && !(root.page === "mine" && root.model.mineAlone.length)
        anchors.horizontalCenter: parent.horizontalCenter
        y: Math.max(160, parent.height * 0.32)
        ui: root.ui
        glyph: root.page
        text: root.page === "downloads" ? root.model.tr("Nothing is being installed") : root.page === "library" ? root.only ? root.model.tr("Everything is up to date") : root.model.tr("No programs yet") : root.model.tr("The list is empty")
    }
}
