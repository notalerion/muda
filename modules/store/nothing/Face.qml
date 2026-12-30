// SPDX-License-Identifier: GPL-3.0-or-later
// The store in the look of the nothing style: black, hairlines, names in dots, programs without their colours
// until the pointer is on them. Red only for warnings and what failed.
// model: ../Store.qml, look: ../Look.qml. parts: the pieces of modules/services/nothing, parts/parts: those of the task manager.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls.Basic
import Quickshell
import "parts" as Parts
import "parts/parts" as Dots

FocusScope {
    id: root

    required property var model
    required property var look

    // What the parts read
    readonly property bool dark: look.dark
    readonly property color base: look.base
    readonly property color card: look.content
    readonly property color hover: look.hover
    readonly property color line: look.line
    readonly property color text: look.text
    readonly property color soft: dark ? "#bdbdbd" : "#3a3a3a"
    readonly property color dim: look.dim
    readonly property color dotOff: look.dotOff
    readonly property color red: look.red
    readonly property string font: look.font
    readonly property string monoFont: look.monoFont
    readonly property string dotFont: look.dotFont

    readonly property bool wide: width >= 860
    readonly property string page: model.page
    readonly property var places: [["home", root.model.tr("Home"), 0], ["library", root.model.tr("Library"), root.model.updatesCount], ["downloads", root.model.tr("Downloads"), root.model.busyCount], ["mine", root.model.tr("My apps"), 0]]
    readonly property string title: page === "library" ? model.tr("Library") : page === "downloads" ? model.tr("Downloads") : page === "mine" ? model.tr("My apps") : page === "kind" ? model.kindName(model.kind) : page === "search" ? model.query : ""

    function takeKeys(): void {
        const came = !view.activeFocus;
        search.release();
        view.forceActiveFocus();
        if (came && root.page === "search")
            view.item?.first();
    }

    focus: true
    Keys.onPressed: event => {
        const ctrl = event.modifiers & Qt.ControlModifier, alt = event.modifiers & Qt.AltModifier;
        if (ctrl && event.key === Qt.Key_F)
            search.focusInput();
        else if ((event.key === Qt.Key_Escape || event.key === Qt.Key_Back || alt && event.key === Qt.Key_Left) && root.model.canBack)
            root.model.back();
        else if (event.key === Qt.Key_Down)
            root.takeKeys();
        else
            return;
        event.accepted = true;
    }

    Connections {
        target: root.model

        function onPageChanged(): void {
            // The last letter deleted leaves the search, but not its field
            if (root.page !== "search" && !search.typing)
                root.takeKeys();
        }

        function onQueryChanged(): void {
            if (search.text !== root.model.query)
                search.text = root.model.query;
        }

        function onSaid(what: string): void {
            notice.said = what;
            gone.restart();
        }

        function onCopied(what: string): void {
            notice.said = root.model.tr("Copied");
            gone.restart();
        }
    }

    Rectangle {
        anchors.fill: parent
        color: root.base
    }

    // A place at the left: a dot when it is the open one
    component Place: Item {
        id: place

        property string word: ""
        property int amount: 0
        property bool current: false
        signal clicked

        width: parent?.width ?? 0
        height: 36
        activeFocusOnTab: true
        Accessible.role: Accessible.Button
        Accessible.name: amount ? `${word}, ${amount}` : word
        Accessible.checked: current
        Accessible.onPressAction: clicked()
        Keys.onSpacePressed: clicked()
        Keys.onReturnPressed: clicked()
        Keys.onEnterPressed: clicked()

        Rectangle {
            visible: place.current
            anchors.verticalCenter: parent.verticalCenter
            width: 6
            height: 6
            radius: 3
            color: root.text
        }

        Dots.Words {
            x: place.current ? 16 : 0
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - x - number.width - 8
            ui: root
            size: 15
            color: place.current || over.containsMouse ? root.text : root.dim
            font.underline: place.activeFocus
            text: place.word

            Behavior on x {
                NumberAnimation {
                    duration: 120
                    easing.type: Easing.OutCubic
                }
            }
        }

        Dots.Digits {
            id: number

            visible: place.amount > 0
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            ui: root
            size: 22
            text: place.amount || ""
        }

        MouseArea {
            id: over

            anchors.fill: parent
            hoverEnabled: true
            onClicked: place.clicked()
        }
    }

    Flickable {
        id: side

        visible: root.wide
        y: 76
        width: 232
        height: parent.height - y
        contentHeight: sideColumn.height + 24
        boundsBehavior: Flickable.StopAtBounds
        clip: true

        Column {
            id: sideColumn

            x: 24
            width: 184

            Repeater {
                model: root.places

                Place {
                    required property var modelData

                    word: modelData[1]
                    amount: modelData[2]
                    current: root.page === modelData[0]
                    onClicked: root.model.visit(modelData[0], "")
                }
            }

            Item {
                width: parent.width
                height: 33

                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width
                    height: 1
                    color: root.line
                }
            }

            Repeater {
                model: root.model.kinds

                Place {
                    required property var modelData

                    word: modelData.name
                    current: root.page === "kind" && root.model.kind === modelData.id
                    onClicked: root.model.visit("kind", modelData.id)
                }
            }
        }
    }

    Rectangle {
        visible: root.wide
        x: side.width
        width: 1
        height: parent.height
        color: root.line
    }

    Dots.Field {
        id: search

        property bool typing: false

        x: root.wide ? 20 : 24
        y: 22
        width: root.wide ? 192 : parent.width - 48
        ui: root
        placeholder: root.model.tr("Search")
        Accessible.role: Accessible.EditableText
        Accessible.name: placeholder
        onEdited: value => {
            typing = true;
            root.model.search(value);
            typing = false;
        }
        onAccepted: root.takeKeys()
    }

    Flickable {
        id: strip

        visible: !root.wide
        x: 24
        y: 66
        width: parent.width - 48
        height: 32
        contentWidth: pills.width
        boundsBehavior: Flickable.StopAtBounds
        clip: true

        Row {
            id: pills

            spacing: 8

            Repeater {
                model: root.places

                Parts.Key {
                    required property var modelData

                    ui: root
                    current: root.page === modelData[0]
                    text: modelData[2] ? `${modelData[1]} ${modelData[2]}` : modelData[1]
                    onClicked: root.model.visit(modelData[0], "")
                }
            }
        }
    }

    // --- Right ---
    Item {
        id: main

        x: root.wide ? side.width + 1 : 0
        y: root.wide ? 0 : 106
        width: parent.width - x
        height: parent.height - y

        Column {
            id: head

            x: 24
            width: parent.width - 48
            topPadding: root.wide ? 20 : 4

            Item {
                visible: root.title !== "" || root.model.canBack
                width: parent.width
                height: 48

                Parts.Key {
                    id: goBack

                    visible: root.model.canBack
                    anchors.verticalCenter: parent.verticalCenter
                    ui: root
                    text: "←"
                    about: root.model.tr("Back")
                    onClicked: root.model.back()
                }

                Dots.Digits {
                    x: goBack.visible ? goBack.width + 16 : 0
                    anchors.verticalCenter: parent.verticalCenter
                    width: tools.x - x - 16
                    elide: Text.ElideRight
                    ui: root
                    size: 30
                    text: root.title
                    Accessible.role: Accessible.Heading
                }

                Row {
                    id: tools

                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 8

                    Parts.Key {
                        visible: root.page === "library" && root.model.updatesCount > 0
                        enabled: !root.model.jobs.some(j => j.verb === "updateAll" && root.model.isActive(j))
                        ui: root
                        current: true
                        text: root.model.tr("Update all")
                        onClicked: root.model.updateAll()
                    }

                    Parts.Key {
                        visible: root.page === "downloads" && root.model.jobs.length > root.model.busyCount
                        ui: root
                        text: root.model.tr("Clear")
                        onClicked: root.model.clearJobs()
                    }

                    Parts.Key {
                        visible: root.page === "mine"
                        ui: root
                        text: root.model.tr("Open a list")
                        onClicked: root.model.openList()
                    }

                    Parts.Key {
                        visible: root.page === "mine"
                        enabled: root.model.pickedCount > 0
                        ui: root
                        current: true
                        text: root.model.mineFile ? root.model.tr("Install %1").arg(root.model.pickedCount) : root.model.tr("Save")
                        onClicked: root.model.mineFile ? root.model.installPicked() : root.model.saveList()
                    }
                }
            }

            Item {
                visible: root.model.tooOld
                width: parent.width
                height: 48

                Dots.Words {
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - first.width - 12
                    ui: root
                    text: root.model.tr("Update first, then you can install new programs.")
                }

                Parts.Key {
                    id: first

                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    ui: root
                    text: root.model.tr("Update")
                    onClicked: root.model.updateAll()
                }
            }

            Item {
                width: 1
                height: 8
            }
        }

        Loader {
            id: view

            y: head.height
            width: parent.width
            height: parent.height - y
            focus: true
            sourceComponent: root.page === "home" ? home : root.page === "app" ? app : root.page === "search" || root.page === "kind" ? found : lines
        }

        Component {
            id: home

            Home {
                ui: root
            }
        }

        Component {
            id: app

            AppPage {
                ui: root
            }
        }

        Component {
            id: found

            GridView {
                id: grid

                // From the search: the first result is marked, once the words are answered
                property bool marks: false

                function first(): void {
                    grid.marks = root.model.searching;
                    if (!grid.marks)
                        grid.currentIndex = grid.count ? 0 : -1;
                }

                Connections {
                    target: root.model

                    function onSearchingChanged(): void {
                        if (grid.marks)
                            Qt.callLater(grid.first);
                    }

                    function onQueryChanged(): void {
                        grid.marks = false;
                        grid.currentIndex = -1;
                    }
                }

                leftMargin: 14
                topMargin: 4
                currentIndex: -1            // no ring before the arrows are used
                bottomMargin: 16
                cellWidth: Math.floor((width - 28) / Math.max(1, Math.min(Math.max(1, count), Math.floor((width - 28) / 380))))    // a single row fills the width
                cellHeight: 76
                clip: true
                focus: true
                boundsBehavior: Flickable.StopAtBounds
                onContentYChanged: if (contentY > contentHeight - 2 * height) Qt.callLater(root.model.more)
                model: ScriptModel {
                    values: root.model.shown
                }
                ScrollBar.vertical: Dots.Bar {
                    ui: root
                }

                delegate: Line {
                    required property string modelData

                    width: grid.cellWidth - 8
                    ui: root
                    ident: modelData
                    onClicked: root.model.visit("app", ident)
                }

                // The words go out only when asked for
                footer: Item {
                    width: grid.width - 28
                    height: visible ? 72 : 0
                    visible: root.page === "search" && root.model.sources.aur && !root.model.askedAur && root.model.query !== "" && !root.model.searching

                    Parts.Key {
                        anchors.centerIn: parent
                        ui: root
                        text: root.model.tr("Look among programs made by other users")
                        onClicked: root.model.searchAur()
                    }
                }

                Nobody {
                    readonly property bool busy: root.model.searching || root.model.reading || !root.model.ready

                    parent: grid
                    visible: grid.count === 0
                    mark: busy ? "..." : "0"
                    says: busy ? root.model.reading ? root.model.tr("Reading the lists of programs") : root.model.tr("Searching") : root.model.query ? root.model.tr("No program is called “%1”").arg(root.model.query) : root.model.tr("There is nothing here yet")
                }
            }
        }

        Component {
            id: lines

            ListView {
                id: list

                readonly property var m: root.model
                readonly property string kind: root.page

                leftMargin: 10
                topMargin: 4
                currentIndex: -1            // no ring before the arrows are used
                bottomMargin: 16
                clip: true
                focus: true
                boundsBehavior: Flickable.StopAtBounds
                model: ScriptModel {
                    values: list.kind === "downloads" ? list.m.jobs : list.kind === "mine" ? list.m.mine : list.m.installed
                    objectProp: "id"
                }
                ScrollBar.vertical: Dots.Bar {
                    ui: root
                }
                footer: Column {
                    width: list.width - 24
                    visible: list.kind === "mine" && list.m.mineAlone.length > 0
                    height: visible ? implicitHeight : 0

                    Dots.Words {
                        width: parent.width
                        topPadding: 28
                        bottomPadding: 8
                        leftPadding: 14
                        ui: root
                        size: 14
                        color: root.dim
                        wrapMode: Text.Wrap
                        text: list.m.aloneText
                        Accessible.role: Accessible.Heading
                    }

                    Repeater {
                        model: list.kind === "mine" ? list.m.mineAlone : []

                        Line {
                            id: alone

                            required property var modelData

                            width: parent?.width ?? 0
                            ui: root
                            ident: modelData.id
                            app: modelData
                            get: false
                            under: list.m.tr("Look at its build file first")
                            onClicked: list.m.visit("app", ident)

                            Parts.Key {
                                ui: root
                                text: list.m.tr("See details")
                                onClicked: list.m.visit("app", alone.ident)
                            }
                        }
                    }
                }

                delegate: Line {
                    id: line

                    required property var modelData
                    // The model keeps the first object of a name, so an opened list would show old ticks
                    readonly property var entry: list.kind === "mine" ? list.m.mine.find(e => e.id === modelData.id) ?? modelData : modelData
                    readonly property bool mine: list.kind === "mine"
                    readonly property bool job: list.kind === "downloads"

                    width: list.width - 24
                    ui: root
                    ident: job ? modelData.app : modelData.id
                    app: root.model.appById[ident] ?? modelData
                    get: list.kind === "library"
                    opacity: mine && !entry.usable ? 0.4 : 1
                    wrong: job && modelData.state === "failed"
                    under: mine ? [list.m.sourceName(entry.source), entry.state === "missing" ? list.m.tr("No longer offered") : list.m.mineFile && entry.state === "installed" ? list.m.tr("Installed") : ""].filter(t => t).join(", ") : job ? modelData.text : line.app?.summary || [modelData.version, list.m.sizeText(modelData.size)].filter(t => t).join(", ")
                    onClicked: {
                        if (mine)
                            list.m.pick(modelData.id, !entry.picked);
                        else if (ident)
                            list.m.visit("app", ident);
                    }

                    Parts.Key {
                        visible: list.kind === "library" && !line.modelData.keep && ["open", "installed", "update"].includes(list.m.actionOf(line.ident).state)
                        ui: root
                        text: list.m.tr("Remove")
                        onClicked: list.m.remove(line.ident)
                    }

                    // Twenty dots for how far it is
                    Row {
                        visible: line.job && line.modelData.state === "working" && root.width > 560
                        anchors.verticalCenter: parent?.verticalCenter
                        spacing: 4

                        Repeater {
                            model: 20

                            Rectangle {
                                required property int index

                                width: 5
                                height: 5
                                radius: 2.5
                                color: index < Math.round((line.modelData.progress ?? 0) * 20) ? root.text : root.dotOff
                            }
                        }
                    }

                    Parts.Key {
                        visible: line.job && (list.m.isActive(line.modelData) ? line.modelData.cancel : line.modelData.state === "failed")
                        ui: root
                        text: line.modelData.state === "failed" ? list.m.tr("Try again") : list.m.tr("Cancel")
                        onClicked: line.modelData.state === "failed" ? list.m.again(line.modelData) : list.m.cancel(line.modelData.id)
                    }

                    // Ticked: a full dot
                    Rectangle {
                        visible: line.mine
                        anchors.verticalCenter: parent?.verticalCenter
                        width: 20
                        height: 20
                        radius: 10
                        color: "transparent"
                        border.width: 1
                        border.color: line.entry.picked ? root.text : root.dim

                        Rectangle {
                            visible: line.entry.picked === true
                            anchors.centerIn: parent
                            width: 12
                            height: 12
                            radius: 6
                            color: root.text
                        }
                    }
                }

                Nobody {
                    parent: list
                    visible: list.count === 0 && !(list.kind === "mine" && list.m.mineAlone.length)
                    mark: "0"
                    says: list.kind === "downloads" ? list.m.tr("Nothing is being installed") : list.m.tr("There is nothing here yet")
                }
            }
        }
    }

    component Nobody: Column {
        id: nobody

        property string mark: ""
        property string says: ""

        anchors.centerIn: parent
        width: Math.min(360, (parent?.width ?? 0) - 48)
        spacing: 16

        Dots.Digits {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            ui: root
            color: root.dim
            text: nobody.mark
        }

        Dots.Words {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            ui: root
            color: root.dim
            text: nobody.says
        }
    }

    // --- What went wrong, and short notes ---
    Rectangle {
        id: notice

        property string said: ""
        readonly property bool wrong: root.model.error !== ""

        visible: wrong || said !== ""
        anchors.horizontalCenter: main.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 20
        width: Math.min(noticeWords.implicitWidth + (wrong ? 58 + close.width : 44), main.width - 32)
        height: noticeWords.height + 24
        radius: 20
        color: root.text
        Accessible.role: Accessible.AlertMessage
        Accessible.name: noticeWords.text

        Timer {
            id: gone

            interval: 2200
            onTriggered: notice.said = ""
        }

        Rectangle {
            visible: notice.wrong
            x: 18
            anchors.verticalCenter: parent.verticalCenter
            width: 8
            height: 8
            radius: 4
            color: root.red
        }

        Dots.Words {
            id: noticeWords

            x: notice.wrong ? 36 : 22
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - x - (notice.wrong ? close.width + 20 : 22)
            ui: root
            color: root.base
            wrapMode: Text.Wrap
            maximumLineCount: 4
            text: notice.wrong ? root.model.error : notice.said
        }

        Dots.Words {
            id: close

            visible: notice.wrong
            anchors.right: parent.right
            anchors.rightMargin: 18
            anchors.verticalCenter: parent.verticalCenter
            ui: root
            color: root.base
            opacity: 0.6
            text: root.model.tr("Close")
            activeFocusOnTab: visible
            font.underline: activeFocus
            Accessible.role: Accessible.Button
            Accessible.name: text
            Accessible.onPressAction: root.model.error = ""
            Keys.onReturnPressed: root.model.error = ""

            MouseArea {
                anchors.fill: parent
                anchors.margins: -10
                onClicked: root.model.error = ""
            }
        }
    }

    Script {
        anchors.fill: parent
        ui: root
        onDone: root.takeKeys()
    }

    Ask {
        anchors.fill: parent
        ui: root
        onDone: root.takeKeys()
    }
}
