// SPDX-License-Identifier: GPL-3.0-or-later
// Services in the look of Caelestia's own settings: search and places at the left, joined rows at the right.
// Sizes and shapes: shell/modules/nexus and its tokens.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls.Basic
import Quickshell

FocusScope {
    id: face

    required property var model
    required property var look

    readonly property bool wide: width >= 820
    readonly property var symbols: ({ network: "lan", media: "graphic_eq", development: "code", databases: "database", desktop: "desktop_windows", system: "settings", other: "deployed_code" })
    property string opened: ""          // the row that shows more
    property bool byKeys: false
    property bool keysUsed: false       // the ring around the chosen row is for the keyboard

    function visit(page: string): void {
        face.model.page = page;
        Qt.callLater(face.toTop);
    }

    Binding {
        target: face.model
        property: "lineOpen"
        value: face.opened !== ""
        Component.onDestruction: if (face.model) face.model.lineOpen = false
    }

    function toggle(id: string, keys: bool): void {
        face.keysUsed = keys;
        face.opened = face.opened === id ? "" : id;
        face.model.choose(id);
        list.forceActiveFocus();
    }

    // Trouble, favourites and the state are the groups; another order has only the first two
    function group(id: string): string {
        const m = face.model, s = m.serviceById[id];
        if (!s)
            return "";
        if (m.inTrouble(s))
            return m.tr("Needs attention");
        if (s.pinned)
            return m.tr("Favorites");
        if (m.sortBy !== "state")
            return m.tr("All");
        return s.state === "stopped" ? m.tr("Stopped") : m.tr("Running");
    }

    // The list gets its rows first, and only then what makes them higher or lower: a ListView whose rows
    // change their height while it takes in and drops others keeps ghosts of them
    readonly property var wanted: model.portsShown ? model.shownPorts : model.shown
    property var ids: []
    property var marks: ({})            // id -> { heading, top, first, last }
    onWantedChanged: arrange()

    function arrange(): void {
        const next = {}, ids = face.wanted;
        let before = null;
        ids.forEach((id, i) => {
            const group = face.model.portsShown ? "" : face.group(id);
            const first = i === 0 || group !== before;
            next[id] = { heading: first ? group : "", top: i === 0, first: first, last: true };
            if (!first)
                next[ids[i - 1]].last = false;
            before = group;
        });
        face.ids = ids;
        face.marks = next;
    }

    function toTop(): void {
        list.forceLayout();
        list.positionViewAtBeginning();
    }

    function show(id: string): void {
        const at = face.ids.indexOf(id);
        if (at >= 0)
            list.positionViewAtIndex(at, ListView.Contain);
    }

    Connections {
        target: face.model

        // Sent here from a port, a service or ./open: open it. The arrow keys only walk
        function onSelectedChanged(): void {
            if (!face.byKeys && face.model.selected)
                face.opened = face.model.selected;
            Qt.callLater(face.show, face.model.selected);
        }

        function onSelectedPortChanged(): void {
            if (!face.byKeys && face.model.selectedPort)
                face.opened = face.model.selectedPort;
            Qt.callLater(face.show, face.model.selectedPort);
        }

        function onPageChanged(): void {
            Qt.callLater(face.toTop);
        }

        function onKindChanged(): void {
            Qt.callLater(face.toTop);
        }

        function onQueryChanged(): void {
            Qt.callLater(face.toTop);
        }

        function onLogIdChanged(): void {
            if (!face.model.logId)
                list.forceActiveFocus();
        }

        function onAskingChanged(): void {
            if (!face.model.asking)
                list.forceActiveFocus();
        }
    }

    Keys.onPressed: event => {
        const m = face.model;
        const page = Math.max(1, Math.floor(list.height / 66) - 1);
        const step = ({ [Qt.Key_Down]: 1, [Qt.Key_Up]: -1, [Qt.Key_PageDown]: page, [Qt.Key_PageUp]: -page, [Qt.Key_Home]: -100000, [Qt.Key_End]: 100000 })[event.key];
        const at = m.chosen;
        if (event.modifiers & Qt.ControlModifier) {
            if (event.key === Qt.Key_F)
                (face.wide ? search : topSearch).take();
            else if (event.key === Qt.Key_1)
                face.visit("services");
            else if (event.key === Qt.Key_2)
                face.visit("ports");
            else if (event.key === Qt.Key_L && !face.model.portsShown && at)
                m.openLog(at);
            else if (event.key === Qt.Key_C && face.model.portsShown && at)
                m.copyAddress(at);
            else
                return;
        } else if (step) {
            face.byKeys = face.keysUsed = true;
            m.move(step);
            face.byKeys = false;
        } else if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) && at)
            face.toggle(at, true);
        else if (event.key === Qt.Key_Escape && face.opened)
            face.opened = "";
        else if (event.key === Qt.Key_Escape && m.query)
            m.query = "";
        else if (event.text.trim() && !(event.modifiers & Qt.AltModifier)) {
            m.query += event.text;
            const field = face.wide ? search : topSearch;
            field.take();
            field.end();
        } else
            return;
        event.accepted = true;
    }

    // --- Left: search, pages, kinds ---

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

            Search {
                id: search

                width: parent.width
                look: face.look
                hint: face.model.tr("Search")
                text: face.model.query
                onEdited: value => face.model.query = value
                onLeave: list.forceActiveFocus()
            }

            Column {
                width: parent.width
                spacing: 2

                Place {
                    look: face.look
                    first: true
                    icon: "widgets"
                    text: face.model.tr("Services")
                    count: face.model.ready ? face.model.services.length : ""
                    chosen: !face.model.portsShown && face.model.kind === ""
                    onClicked: face.model.visit("services", "")
                }

                Place {
                    look: face.look
                    last: true
                    icon: "settings_ethernet"
                    text: face.model.tr("Open ports")
                    count: face.model.ready ? face.model.summary.ports : ""
                    chosen: face.model.portsShown
                    onClicked: face.model.visit("ports", "")
                }
            }

            Column {
                width: parent.width
                spacing: 2

                Words {
                    x: 12
                    bottomPadding: 6
                    look: face.look
                    strong: true
                    color: face.look.dim
                    text: face.model.tr("Kinds")
                }

                Repeater {
                    model: ScriptModel {
                        values: face.model.kinds.map(k => k.id)
                    }

                    Place {
                        required property string modelData
                        required property int index
                        readonly property var kind: face.model.kinds[index] ?? null

                        look: face.look
                        first: index === 0
                        last: index === face.model.kinds.length - 1
                        icon: face.symbols[modelData]
                        text: kind?.name ?? ""
                        count: kind?.count ?? ""
                        chosen: !face.model.portsShown && face.model.kind === modelData
                        onClicked: face.model.visit("services", modelData)
                    }
                }
            }
        }
    }

    component Leave: Press {
        look: face.look
        icon: "close"
        says: face.model.tr("Close")
        onClicked: Qt.quit()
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

        Item {
            id: main

            anchors.fill: parent
            anchors.leftMargin: face.wide ? 24 : 12
            anchors.rightMargin: anchors.leftMargin
            visible: face.model.logId === ""

            Column {
                id: head

                width: parent.width
                topPadding: face.wide ? 20 : 12
                bottomPadding: 12
                spacing: 14

                Row {
                    visible: !face.wide
                    width: parent.width
                    spacing: 8

                    Search {
                        id: topSearch

                        width: parent.width - 3 * 48 - 24
                        look: face.look
                        hint: face.model.tr("Search")
                        text: face.model.query
                        onEdited: value => face.model.query = value
                        onLeave: list.forceActiveFocus()
                    }

                    Press {
                        implicitHeight: 48
                        look: face.look
                        icon: "widgets"
                        says: face.model.tr("Services")
                        tonal: true
                        chosen: !face.model.portsShown
                        onClicked: face.visit("services")
                    }

                    Press {
                        implicitHeight: 48
                        look: face.look
                        icon: "settings_ethernet"
                        says: face.model.tr("Open ports")
                        tonal: true
                        chosen: face.model.portsShown
                        onClicked: face.visit("ports")
                    }

                    Leave {
                        implicitHeight: 48
                    }
                }

                Row {
                    visible: face.wide
                    width: parent.width

                    Words {
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - leave.width
                        look: face.look
                        font.pixelSize: 28
                        text: face.model.portsShown ? face.model.tr("Open ports") : face.model.kind ? face.model.kindNames[face.model.kind] : face.model.tr("Services")
                        Accessible.role: Accessible.Heading
                    }

                    Leave {
                        id: leave
                    }
                }

                Row {
                    id: tiles

                    readonly property real part: (width - 3 * spacing) / 4

                    width: parent.width
                    spacing: 8

                    Repeater {
                        model: face.model.figures

                        Tile {
                            required property var modelData

                            width: tiles.part
                            look: face.look
                            icon: ({ running: "check_circle", failed: "error", ports: "settings_ethernet", outside: "public" })[modelData.id]
                            count: face.model.summary[modelData.id]
                            text: modelData.id === "outside" && width >= 216 ? face.model.tr("Reachable from outside") : modelData.name
                            alarm: modelData.id === "failed" && count > 0
                            chosen: face.model.isFigure(modelData.id)
                            onClicked: face.model.pickFigure(modelData.id)
                        }
                    }
                }

                // What to show, and the order
                Item {
                    width: parent.width
                    height: 36

                    Flickable {
                        width: Math.min(contentWidth, order.x - 8)
                        height: parent.height
                        contentWidth: chips.width
                        boundsBehavior: Flickable.StopAtBounds
                        clip: true

                        Row {
                            id: chips

                            spacing: 6

                            Repeater {
                                model: face.model.portsShown ? ["", "computer", "outside"] : ["all", "running", "failed", "stopped"]

                                Press {
                                    required property string modelData

                                    implicitHeight: 36
                                    look: face.look
                                    tonal: true
                                    chosen: (face.model.portsShown ? face.model.reach : face.model.show) === modelData
                                    text: {
                                        const m = face.model;
                                        return ({ "": m.tr("All"), computer: m.tr("Only this computer"), outside: m.tr("From outside"), all: m.tr("All"), running: m.tr("Running"), failed: m.tr("Failed"), stopped: m.tr("Stopped") })[modelData];
                                    }
                                    onClicked: {
                                        if (face.model.portsShown)
                                            face.model.reach = modelData;
                                        else
                                            face.model.show = modelData;
                                        Qt.callLater(face.toTop);
                                    }
                                }
                            }

                            // In a narrow window the kinds have no pane of their own
                            Repeater {
                                model: face.wide || face.model.portsShown ? [] : Object.keys(face.symbols)

                                Press {
                                    required property string modelData

                                    visible: face.model.kinds.some(k => k.id === modelData)
                                    implicitHeight: 36
                                    look: face.look
                                    tonal: true
                                    icon: face.symbols[modelData]
                                    text: face.model.kindNames[modelData]
                                    chosen: face.model.kind === modelData
                                    onClicked: {
                                        face.model.kind = chosen ? "" : modelData;
                                        Qt.callLater(face.toTop);
                                    }
                                }
                            }
                        }
                    }

                    Press {
                        id: order

                        readonly property string name: face.model.orders.find(o => o[0] === face.model.order)?.[1] ?? ""

                        anchors.right: parent.right
                        implicitHeight: 36
                        look: face.look
                        icon: "sort"
                        text: face.wide ? name : ""
                        says: face.model.tr("Order: %1").arg(name)
                        onClicked: menu.open()

                        Popup {
                            id: menu

                            x: order.width - width
                            y: order.height + 4
                            width: 220
                            padding: 8
                            onOpened: choices.itemAt(Math.max(0, face.model.orders.findIndex(o => o[0] === face.model.order)))?.forceActiveFocus()
                            onClosed: list.forceActiveFocus()

                            background: Rectangle {
                                radius: 20
                                color: face.look.tone("surfaceContainerHighest", "#31363a", "#e0e2ec")
                            }

                            contentItem: Column {
                                spacing: 2

                                Repeater {
                                    id: choices

                                    model: face.model.orders

                                    Press {
                                        required property var modelData
                                        required property int index

                                        width: parent.width
                                        look: face.look
                                        chosen: face.model.order === modelData[0]
                                        icon: chosen ? face.model.descending ? "arrow_upward" : "arrow_downward" : " "
                                        text: modelData[1]
                                        KeyNavigation.down: choices.itemAt(index + 1)
                                        KeyNavigation.up: choices.itemAt(index - 1)
                                        onClicked: {
                                            face.model.sort(modelData[0]);
                                            menu.close();
                                            Qt.callLater(face.toTop);
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            ListView {
                id: list

                y: head.height
                width: parent.width
                height: parent.height - y
                clip: true
                focus: true
                bottomMargin: 16
                cacheBuffer: 200
                boundsBehavior: Flickable.StopAtBounds
                keyNavigationEnabled: false
                activeFocusOnTab: true
                model: ScriptModel {
                    values: face.ids
                }
                delegate: Loader {
                    id: slot

                    required property string modelData
                    readonly property var mark: face.marks[modelData] ?? { heading: "", top: false, first: false, last: false }

                    // Opening near the edge: all of it comes into view. Later, for the list may be at work now: that crashes
                    onHeightChanged: if (face.opened === modelData) Qt.callLater(face.show, modelData)
                    width: ListView.view.width
                    sourceComponent: /^(tcp|udp):/.test(modelData) ? portRow : serviceRow

                    Component {
                        id: serviceRow

                        ServiceRow {
                            width: slot.width
                            model: face.model
                            look: face.look
                            ident: slot.modelData
                            foremost: slot.mark.top
                            heading: slot.mark.heading
                            last: slot.mark.last
                            chosen: face.keysUsed && list.activeFocus && face.model.selected === ident
                            open: face.opened === ident
                            onClicked: face.toggle(ident, false)
                        }
                    }

                    Component {
                        id: portRow

                        PortRow {
                            width: slot.width
                            model: face.model
                            look: face.look
                            ident: slot.modelData
                            foremost: slot.mark.top
                            first: slot.mark.first
                            last: slot.mark.last
                            chosen: face.keysUsed && list.activeFocus && face.model.selectedPort === ident
                            open: face.opened === ident
                            onClicked: face.toggle(ident, false)
                        }
                    }
                }

                ScrollBar.vertical: scroller
            }

            // Beside the rows, not over them
            Scroller {
                id: scroller

                x: main.width + (face.wide ? 7 : 1)
                y: list.y
                height: list.height - 12
                orientation: Qt.Vertical
                look: face.look
            }

            Empty {
                anchors.fill: list
                visible: list.count === 0
                look: face.look
                icon: !face.model.ready ? "hourglass_top" : face.model.query ? "search_off" : face.model.show === "failed" && !face.model.portsShown ? "check_circle" : "inbox"
                text: face.model.emptyText
            }
        }

        Loader {
            anchors.fill: parent
            active: face.model.logId !== ""
            focus: active
            onLoaded: (item as Item).forceActiveFocus()
            sourceComponent: Log {
                model: face.model
                look: face.look
            }
        }
    }

    Note {
        parent: sheet
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 20
        z: 1
        look: face.look
        model: face.model
    }

    Ask {
        anchors.fill: parent
        model: face.model
        look: face.look
    }
}
