// SPDX-License-Identifier: GPL-3.0-or-later
// The store in the look of Caelestia's own settings: search and places at the left, programs at the right.
// model: ../Store.qml, look: ../Look.qml. parts: the buttons, search and rows of modules/services/default.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls.Basic
import Quickshell
import ".." as Store
import "parts" as Parts

FocusScope {
    id: face

    required property var model
    required property var look

    readonly property bool wide: width >= 820
    readonly property string page: model.page
    readonly property var symbols: ({ popular: "local_fire_department", browsers: "language", web: "language", learn: "school", new: "auto_awesome", talk: "forum", create: "palette", work: "work", code: "code", listen: "play_circle", watch: "play_circle", media: "play_circle", games: "sports_esports", tools: "build" })
    readonly property var signs: ({ home: "home", library: "apps", downloads: "download", mine: "devices", update: "refresh", clear: "clear_all", here: "computer", install: "download", open: "folder_open", save: "save" })
    readonly property string title: page === "home" || page === "app" ? "" : model.title

    function search(): void {
        (face.wide ? sideSearch : topSearch).take();
    }

    function leaveSearch(): void {
        view.forceActiveFocus();
        if (face.page === "search")
            view.item?.first();
    }

    Connections {
        target: face.model

        function onPageChanged(): void {
            // Typing goes on while the results come
            if (face.page !== "search")
                view.forceActiveFocus();
        }

        function onAskingChanged(): void {
            if (!face.model.asking)
                view.forceActiveFocus();
        }
    }

    Keys.onPressed: event => event.accepted = face.model.key(event, face.search, text => {
        const field = face.wide ? sideSearch : topSearch;
        face.model.search(text);
        field.take();
        field.end();
    })

    component Leave: Parts.Press {
        look: face.look
        icon: "close"
        says: face.model.tr("Close")
        onClicked: face.model.askClose()
    }

    // --- Left: search and places ---
    Flickable {
        id: pane

        visible: face.wide
        width: 272
        height: parent.height
        contentHeight: places.height + 32
        boundsBehavior: Flickable.StopAtBounds
        clip: true

        Column {
            id: places

            x: 12
            y: 16
            width: parent.width - 16
            spacing: 16

            Parts.Search {
                id: sideSearch

                width: parent.width
                look: face.look
                hint: face.model.tr("Search programs")
                text: face.model.query
                onEdited: value => face.model.search(value)
                onLeave: face.leaveSearch()
            }

            Column {
                width: parent.width
                spacing: 2

                Parts.Place {
                    look: face.look
                    first: true
                    icon: "home"
                    text: face.model.tr("Home")
                    chosen: face.page === "home"
                    onClicked: face.model.visit("home", "")
                }

                Repeater {
                    model: face.model.kinds

                    Parts.Place {
                        required property var modelData
                        required property int index

                        look: face.look
                        last: index === face.model.kinds.length - 1
                        icon: face.symbols[modelData.id] ?? "category"
                        text: modelData.name
                        chosen: face.page === "kind" && face.model.kind === modelData.id
                        onClicked: face.model.visit("kind", modelData.id)
                    }
                }
            }

            Column {
                width: parent.width
                spacing: 2

                Repeater {
                    model: ["library", "downloads", "mine"]

                    Parts.Place {
                        required property string modelData
                        required property int index
                        readonly property var place: face.model.places.find(p => p.id === modelData)

                        look: face.look
                        first: index === 0
                        last: index === 2
                        icon: face.signs[modelData]
                        text: place.name
                        count: place.count || ""
                        chosen: face.page === modelData
                        onClicked: face.model.visit(modelData, "")
                    }
                }
            }
        }
    }

    // --- Right ---
    Rectangle {
        id: sheet

        x: face.wide ? pane.width + 4 : 0
        y: face.wide ? 12 : 0
        width: parent.width - x - (face.wide ? 12 : 0)
        height: parent.height - y * 2
        radius: face.wide ? 24 : 0
        color: face.look.content

        Column {
            id: head

            x: face.wide ? 24 : 12
            width: parent.width - 2 * x
            topPadding: face.wide ? 16 : 12
            bottomPadding: !face.wide || face.model.tooOld || face.title !== "" || face.model.canBack ? 12 : 0
            spacing: 12

            Row {
                visible: !face.wide
                width: parent.width
                spacing: 4

                Parts.Search {
                    id: topSearch

                    width: parent.width - 5 * 52
                    look: face.look
                    hint: face.model.tr("Search")
                    text: face.model.query
                    onEdited: value => face.model.search(value)
                    onLeave: face.leaveSearch()
                }

                Repeater {
                    model: ["home", "library", "downloads", "mine"]

                    Parts.Press {
                        required property string modelData

                        implicitHeight: 48
                        look: face.look
                        icon: face.signs[modelData]
                        says: face.model.places.find(p => p.id === modelData).name
                        chosen: face.page === modelData
                        onClicked: face.model.visit(modelData, "")
                    }
                }

                Leave {
                    implicitHeight: 48
                }
            }

            // The lists are too old to install from
            Rectangle {
                visible: face.model.tooOld
                width: parent.width
                height: 56
                radius: 20
                color: face.look.tone("tertiaryContainer", "#4a3f5c", "#eedcff")

                Parts.Words {
                    x: 20
                    anchors.verticalCenter: parent.verticalCenter
                    width: first.x - x - 12
                    look: face.look
                    color: face.look.tone("onTertiaryContainer", "#eedcff", "#211634")
                    text: face.model.tr("Update first, then you can install new programs.")
                }

                Parts.Press {
                    id: first

                    anchors.right: parent.right
                    anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    look: face.look
                    filled: true
                    text: face.model.tr("Update")
                    onClicked: face.model.updateAll()
                }
            }

            Item {
                visible: face.wide || face.title !== "" || face.model.canBack
                width: parent.width
                height: 44

                Parts.Press {
                    id: goBack

                    visible: face.model.canBack
                    anchors.verticalCenter: parent.verticalCenter
                    look: face.look
                    icon: "arrow_back"
                    says: face.model.tr("Back")
                    onClicked: face.model.back()
                }

                Parts.Words {
                    x: goBack.visible ? 52 : 0
                    anchors.verticalCenter: parent.verticalCenter
                    width: tools.x - x - 12
                    look: face.look
                    font.pixelSize: face.wide ? 28 : 22
                    text: face.title
                    Accessible.role: Accessible.Heading
                }

                Row {
                    id: tools

                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 8

                    Repeater {
                        model: ScriptModel {
                            values: face.model.deeds
                        }

                        Parts.Press {
                            required property string modelData
                            readonly property var deed: face.model.deed(modelData)

                            enabled: deed.enabled
                            look: face.look
                            filled: deed.main
                            tonal: !deed.main
                            icon: face.signs[modelData]
                            text: face.wide || deed.main ? deed.text : ""
                            says: deed.text
                            onClicked: face.model.doDeed(modelData)
                        }
                    }

                    Leave {
                        visible: face.wide
                    }
                }
            }
        }

        Loader {
            id: view

            y: head.height
            width: parent.width
            height: parent.height - y
            focus: true
            sourceComponent: face.page === "home" ? home : face.page === "app" ? app : face.page === "search" || face.page === "kind" ? found : rows
        }

        Component {
            id: home

            Flickable {
                contentHeight: shelves.height + 32
                boundsBehavior: Flickable.StopAtBounds
                clip: true
                ScrollBar.vertical: Parts.Scroller {
                    look: face.look
                }

                Column {
                    id: shelves

                    x: face.wide ? 24 : 12
                    width: parent.width - 2 * x
                    topPadding: 8
                    spacing: 24

                    Loader {
                        width: parent.width
                        active: face.model.hero !== null && face.model.hero !== undefined
                        visible: active
                        sourceComponent: Hero {
                            model: face.model
                            look: face.look
                        }
                    }

                    Repeater {
                        model: face.model.rows

                        Shelf {
                            required property var modelData

                            width: shelves.width
                            model: face.model
                            look: face.look
                            title: modelData.title
                            kind: face.model.kinds.some(k => k.id === modelData.id) ? modelData.id : ""
                            ids: modelData.ids
                        }
                    }
                }

                Parts.Empty {
                    anchors.fill: parent
                    visible: !face.model.ready
                    look: face.look
                    icon: "hourglass_top"
                    text: face.model.tr("Reading the lists of programs")
                }
            }
        }

        Component {
            id: found

            Store.FoundGrid {
                id: grid

                readonly property int across: Math.max(1, Math.min(Math.max(1, count), Math.floor((width - leftMargin) / 280)))    // a single row fills the width

                store: face.model
                leftMargin: face.wide ? 24 : 12
                rightMargin: leftMargin - 10
                cellWidth: Math.floor((width - leftMargin - rightMargin) / across)
                cellHeight: 138
                ScrollBar.vertical: Parts.Scroller {
                    look: face.look
                }
                // The words go out only when asked for
                footer: Item {
                    width: grid.width
                    height: visible ? 72 : 0
                    visible: face.model.offersAur

                    Parts.Press {
                        anchors.centerIn: parent
                        look: face.look
                        tonal: true
                        icon: "group"
                        text: face.model.tr("Look among programs made by other users")
                        onClicked: face.model.searchAur()
                    }
                }

                delegate: Card {
                    required property string modelData

                    width: grid.cellWidth - 10
                    model: face.model
                    look: face.look
                    ident: modelData
                }

                Parts.Empty {
                    readonly property bool busy: face.model.looking

                    width: grid.width
                    height: grid.height
                    parent: grid
                    visible: grid.count === 0
                    look: face.look
                    icon: busy ? "hourglass_top" : "search_off"
                    text: face.model.emptyText
                }
            }
        }

        Component {
            id: app

            AppPage {
                model: face.model
                look: face.look
            }
        }

        Component {
            id: rows

            ListView {
                id: list

                readonly property var m: face.model

                x: 0
                leftMargin: face.wide ? 24 : 12
                rightMargin: leftMargin
                topMargin: 4
                currentIndex: -1            // no ring before the arrows are used
                bottomMargin: 16
                spacing: 2
                clip: true
                focus: true
                boundsBehavior: Flickable.StopAtBounds
                model: ScriptModel {
                    values: list.m.listed
                }
                ScrollBar.vertical: Parts.Scroller {
                    look: face.look
                }
                footer: Column {
                    width: list.width - 2 * list.leftMargin
                    visible: face.page === "mine" && list.m.mineAlone.length > 0
                    height: visible ? implicitHeight : 0
                    spacing: 2

                    Parts.Words {
                        width: parent.width
                        topPadding: 24
                        bottomPadding: 10
                        leftPadding: 4
                        look: face.look
                        strong: true
                        font.pixelSize: 18
                        wrapMode: Text.Wrap
                        text: list.m.aloneText
                        Accessible.role: Accessible.Heading
                    }

                    Repeater {
                        model: face.page === "mine" ? list.m.mineAlone : []

                        Line {
                            id: alone

                            required property var modelData
                            required property int index

                            width: parent?.width ?? 0
                            model: list.m
                            look: face.look
                            first: index === 0
                            last: index === list.m.mineAlone.length - 1
                            still: true
                            icon: modelData.icon
                            title: modelData.name
                            under: list.m.tr("Look at its build file first")

                            Parts.Press {
                                look: face.look
                                tonal: true
                                text: list.m.tr("See details")
                                says: `${text}: ${alone.title}`
                                onClicked: list.m.visit("app", alone.modelData.id)
                            }
                        }
                    }
                }

                delegate: Line {
                    id: line

                    required property var modelData
                    required property int index
                    readonly property var row: list.m.row(modelData)

                    width: list.width - 2 * list.leftMargin
                    model: list.m
                    look: face.look
                    first: index === 0
                    last: index === list.count - 1
                    icon: row.icon
                    part: row.working ? Math.max(0, row.part) : 0
                    title: row.title
                    wrong: row.wrong
                    opacity: row.dim ? 0.5 : 1
                    under: row.under
                    onClicked: list.m.useRow(modelData)

                    Parts.Press {
                        visible: face.page === "library" && list.m.canRemove(line.row.app)
                        look: face.look
                        icon: "delete"
                        says: list.m.tr("Remove")
                        onClicked: list.m.remove(line.row.app)
                    }

                    Get {
                        visible: face.page === "library"
                        model: list.m
                        look: face.look
                        ident: line.row.app
                    }

                    Parts.Words {
                        visible: line.row.working && line.row.part >= 0
                        anchors.verticalCenter: parent?.verticalCenter
                        look: face.look
                        text: `${Math.round(line.row.part * 100)} %`
                    }

                    Parts.Press {
                        visible: line.row.way !== ""
                        look: face.look
                        tonal: true
                        text: line.row.way === "again" ? list.m.tr("Try again") : list.m.tr("Cancel")
                        onClicked: list.m.pressWay(line.modelData)
                    }

                    Parts.Symbol {
                        visible: face.page === "mine"
                        size: 26
                        fill: line.row.picked ? 1 : 0
                        color: line.row.picked ? face.look.accentColor : face.look.dim
                        text: line.row.picked ? "check_box" : "check_box_outline_blank"
                    }
                }

                Parts.Empty {
                    parent: list
                    width: list.width
                    height: list.height
                    visible: list.count === 0 && text !== ""
                    look: face.look
                    icon: face.page === "downloads" ? "download_done" : "inbox"
                    text: list.m.emptyText
                }
            }
        }
    }

    Parts.Note {
        parent: sheet
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 20
        z: 1
        look: face.look
        model: face.model
        offer: face.model.needsRootCopy ? face.model.tr("Set up") : ""
        onOffered: face.model.rootCopy()
    }

    Script {
        anchors.fill: parent
        model: face.model
        look: face.look
    }

    Parts.Ask {
        anchors.fill: parent
        model: face.model
        look: face.look
    }
}
