// SPDX-License-Identifier: GPL-3.0-or-later
// The store in the look of Caelestia's own settings: search and places at the left, programs at the right.
// model: ../Store.qml, look: ../Look.qml. parts: the buttons, search and rows of modules/services/default.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls.Basic
import Quickshell
import "parts" as Parts

FocusScope {
    id: face

    required property var model
    required property var look

    readonly property bool wide: width >= 820
    readonly property string page: model.page
    readonly property var symbols: ({ popular: "local_fire_department", browsers: "language", web: "language", learn: "school", new: "auto_awesome", talk: "forum", create: "palette", work: "work", code: "code", listen: "play_circle", watch: "play_circle", media: "play_circle", games: "sports_esports", tools: "build" })
    readonly property string title: page === "library" ? model.tr("Library") : page === "downloads" ? model.tr("Downloads") : page === "mine" ? model.tr("My apps") : page === "kind" ? model.kindName(model.kind) : page === "search" ? model.tr("Results for “%1”").arg(model.query) : ""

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

        function onSaid(what: string): void {
            note.say(what, false);
        }

        function onCopied(what: string): void {
            note.say(face.model.tr("Copied"), false);
        }

        function onErrorChanged(): void {
            if (face.model.error)
                note.say(face.model.error, true);
        }
    }

    Keys.onPressed: event => {
        const ctrl = event.modifiers & Qt.ControlModifier, alt = event.modifiers & Qt.AltModifier;
        if (ctrl && event.key === Qt.Key_F)
            face.search();
        else if ((event.key === Qt.Key_Escape || event.key === Qt.Key_Back || alt && event.key === Qt.Key_Left) && face.model.canBack)
            face.model.back();
        else if (event.text.trim() && !ctrl && !alt) {
            const field = face.wide ? sideSearch : topSearch;
            face.model.search(event.text);
            field.take();
            field.end();
        } else
            return;
        event.accepted = true;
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

                Parts.Place {
                    look: face.look
                    first: true
                    icon: "apps"
                    text: face.model.tr("Library")
                    count: face.model.updatesCount || ""
                    chosen: face.page === "library"
                    onClicked: face.model.visit("library", "")
                }

                Parts.Place {
                    look: face.look
                    icon: "download"
                    text: face.model.tr("Downloads")
                    count: face.model.busyCount || ""
                    chosen: face.page === "downloads"
                    onClicked: face.model.visit("downloads", "")
                }

                Parts.Place {
                    look: face.look
                    last: true
                    icon: "devices"
                    text: face.model.tr("My apps")
                    chosen: face.page === "mine"
                    onClicked: face.model.visit("mine", "")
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

                    width: parent.width - 4 * 52
                    look: face.look
                    hint: face.model.tr("Search")
                    text: face.model.query
                    onEdited: value => face.model.search(value)
                    onLeave: face.leaveSearch()
                }

                Repeater {
                    model: [["home", "home", face.model.tr("Home")], ["library", "apps", face.model.tr("Library")], ["downloads", "download", face.model.tr("Downloads")], ["mine", "devices", face.model.tr("My apps")]]

                    Parts.Press {
                        required property var modelData

                        implicitHeight: 48
                        look: face.look
                        icon: modelData[1]
                        says: modelData[2]
                        chosen: face.page === modelData[0]
                        onClicked: face.model.visit(modelData[0], "")
                    }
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
                visible: face.title !== "" || face.model.canBack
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

                    Parts.Press {
                        visible: face.page === "library" && face.model.updatesCount > 0
                        enabled: !face.model.jobs.some(j => j.verb === "updateAll" && face.model.isActive(j))
                        look: face.look
                        filled: true
                        icon: "refresh"
                        text: face.model.tr("Update all")
                        onClicked: face.model.updateAll()
                    }

                    Parts.Press {
                        visible: face.page === "downloads" && face.model.jobs.length > face.model.busyCount
                        look: face.look
                        tonal: true
                        text: face.model.tr("Clear")
                        onClicked: face.model.clearJobs()
                    }

                    Parts.Press {
                        visible: face.page === "mine"
                        look: face.look
                        tonal: true
                        icon: "folder_open"
                        text: face.wide ? face.model.tr("Open a list") : ""
                        says: face.model.tr("Open a list")
                        onClicked: face.model.openList()
                    }

                    Parts.Press {
                        visible: face.page === "mine" && face.model.mineFile === ""
                        look: face.look
                        tonal: true
                        icon: "save"
                        text: face.wide ? face.model.tr("Save") : ""
                        says: face.model.tr("Save")
                        onClicked: face.model.saveList()
                    }

                    Parts.Press {
                        visible: face.page === "mine" && face.model.mineFile !== ""
                        enabled: face.model.pickedCount > 0
                        look: face.look
                        filled: true
                        icon: "download"
                        text: face.model.tr("Install %1").arg(face.model.pickedCount)
                        onClicked: face.model.installPicked()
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

            GridView {
                id: grid

                readonly property int across: Math.max(1, Math.min(Math.max(1, count), Math.floor((width - leftMargin) / 280)))    // a single row fills the width

                // From the search: the first result is marked, once the words are answered
                property bool marks: false

                function first(): void {
                    grid.marks = face.model.searching;
                    if (!grid.marks)
                        grid.currentIndex = grid.count ? 0 : -1;
                }

                Connections {
                    target: face.model

                    function onSearchingChanged(): void {
                        if (grid.marks)
                            Qt.callLater(grid.first);
                    }

                    function onQueryChanged(): void {
                        grid.marks = false;
                        grid.currentIndex = -1;
                    }
                }

                leftMargin: face.wide ? 24 : 12
                rightMargin: leftMargin - 10
                topMargin: 4
                currentIndex: -1            // no ring before the arrows are used
                bottomMargin: 16
                cellWidth: Math.floor((width - leftMargin - rightMargin) / across)
                cellHeight: 138
                clip: true
                focus: true
                keyNavigationEnabled: true
                boundsBehavior: Flickable.StopAtBounds
                model: ScriptModel {
                    values: face.model.shown
                }
                ScrollBar.vertical: Parts.Scroller {
                    look: face.look
                }
                onContentYChanged: if (contentY > contentHeight - 2 * height) Qt.callLater(face.model.more)
                // The words go out only when asked for
                footer: Item {
                    width: grid.width
                    height: visible ? 72 : 0
                    visible: face.page === "search" && face.model.sources.aur && !face.model.askedAur && face.model.query !== "" && !face.model.searching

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
                    readonly property bool busy: face.model.searching || face.model.reading || !face.model.ready

                    width: grid.width
                    height: grid.height
                    parent: grid
                    visible: grid.count === 0
                    look: face.look
                    icon: busy ? "hourglass_top" : "search_off"
                    text: busy ? face.model.reading ? face.model.tr("Reading the lists of programs") : face.model.tr("Searching") : face.model.query ? face.model.tr("No program is called “%1”").arg(face.model.query) : face.model.tr("There is nothing here yet")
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
                readonly property var entries: face.page === "downloads" ? m.jobs : face.page === "mine" ? m.mine : m.installed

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
                    values: list.entries
                    objectProp: "id"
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
                            press: false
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
                    // The model keeps the first object of a name, so an opened list would show old ticks
                    readonly property var entry: face.page === "mine" ? list.m.mine.find(e => e.id === modelData.id) ?? modelData : modelData
                    required property int index
                    readonly property var it: list.m.appById[ident] ?? modelData
                    readonly property bool mine: face.page === "mine"
                    readonly property bool job: face.page === "downloads"
                    readonly property string ident: job ? modelData.app : modelData.id

                    width: list.width - 2 * list.leftMargin
                    model: list.m
                    look: face.look
                    first: index === 0
                    last: index === list.count - 1
                    icon: it.icon ?? ""
                    part: job && modelData.state === "working" ? Math.max(0, modelData.progress) : 0
                    title: it.name ?? ident
                    wrong: job && modelData.state === "failed"
                    opacity: mine && !entry.usable ? 0.5 : 1
                    under: mine ? [list.m.sourceName(entry.source), entry.state === "missing" ? list.m.tr("No longer offered") : list.m.mineFile && entry.state === "installed" ? list.m.tr("Installed") : ""].filter(t => t).join(", ") : job ? modelData.text : it.summary || [modelData.version, list.m.sizeText(modelData.size)].filter(t => t).join(", ")
                    onClicked: {
                        if (mine)
                            list.m.pick(modelData.id, !entry.picked);
                        else if (ident)
                            list.m.visit("app", ident);
                    }

                    Parts.Press {
                        visible: face.page === "library" && !line.modelData.keep && ["open", "installed", "update"].includes(list.m.actionOf(line.ident).state)
                        look: face.look
                        icon: "delete"
                        says: list.m.tr("Remove")
                        onClicked: list.m.remove(line.ident)
                    }

                    Get {
                        visible: !line.mine && !line.job
                        model: list.m
                        look: face.look
                        ident: line.ident
                    }

                    Parts.Words {
                        visible: line.job && line.modelData.state === "working" && line.modelData.progress >= 0
                        anchors.verticalCenter: parent?.verticalCenter
                        look: face.look
                        text: `${Math.round(line.modelData.progress * 100)} %`
                    }

                    Parts.Press {
                        visible: line.job && (list.m.isActive(line.modelData) ? line.modelData.cancel : line.modelData.state === "failed")
                        look: face.look
                        tonal: true
                        text: line.modelData.state === "failed" ? list.m.tr("Try again") : list.m.tr("Cancel")
                        onClicked: line.modelData.state === "failed" ? list.m.again(line.modelData) : list.m.cancel(line.modelData.id)
                    }

                    Parts.Symbol {
                        visible: line.mine
                        size: 26
                        fill: line.entry.picked ? 1 : 0
                        color: line.entry.picked ? face.look.accentColor : face.look.dim
                        text: line.entry.picked ? "check_box" : "check_box_outline_blank"
                    }
                }

                Parts.Empty {
                    parent: list
                    width: list.width
                    height: list.height
                    visible: list.count === 0 && !(face.page === "mine" && list.m.mineAlone.length)
                    look: face.look
                    icon: face.page === "downloads" ? "download_done" : "inbox"
                    text: face.page === "downloads" ? list.m.tr("Nothing is being installed") : list.m.tr("There is nothing here yet")
                }
            }
        }
    }

    // --- Short notes ---
    Rectangle {
        id: note

        property bool bad: false

        function say(what: string, wrong: bool): void {
            words.text = what;
            note.bad = wrong;
            note.opacity = 1;
            fade.restart();
        }

        function hide(): void {
            note.opacity = 0;
            face.model.error = "";
        }

        anchors.horizontalCenter: sheet.horizontalCenter
        anchors.bottom: sheet.bottom
        anchors.bottomMargin: 20
        width: Math.min(words.implicitWidth + 40 + (bad ? 40 : 0) + setUp.room, sheet.width - 40)
        height: words.height + 28
        radius: 16
        visible: opacity > 0
        opacity: 0
        color: face.look.tone("inverseSurface", "#e0e3e8", "#2d3135")
        Accessible.role: Accessible.AlertMessage
        Accessible.name: words.text

        Behavior on opacity {
            NumberAnimation {
                duration: 200
            }
        }

        Timer {
            id: fade

            interval: note.bad ? 9000 : 1800
            onTriggered: note.hide()
        }

        Parts.Words {
            id: words

            x: 20
            anchors.verticalCenter: parent.verticalCenter
            width: note.width - 40 - (note.bad ? 40 : 0) - setUp.room
            look: face.look
            wrapMode: Text.Wrap
            color: face.look.tone("inverseOnSurface", "#2d3135", "#eff1f6")
        }

        Parts.Press {
            id: setUp

            readonly property real room: visible ? width + 8 : 0

            visible: note.bad && face.model.needsRootCopy
            anchors.right: parent.right
            anchors.rightMargin: 48
            anchors.verticalCenter: parent.verticalCenter
            implicitHeight: 32
            look: face.look
            ink: words.color
            text: face.model.tr("Set up")
            onClicked: face.model.rootCopy()
        }

        Parts.Press {
            visible: note.bad
            anchors.right: parent.right
            anchors.rightMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            implicitHeight: 32
            look: face.look
            ink: words.color
            icon: "close"
            says: face.model.tr("Close")
            onClicked: note.hide()
        }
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
