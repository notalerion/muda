// SPDX-License-Identifier: GPL-3.0-or-later
// Services in the look of the nothing style: a dot for every service, four big numbers, and one quiet
// list whose lines open where they are. Red only for what has failed.
// model: ../Services.qml. look: ../Look.qml.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls.Basic
import Quickshell
import "parts" as Parts

FocusScope {
    id: root

    required property var model
    required property var look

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
    readonly property bool ports: model.page === "ports"
    readonly property bool logOpen: model.logId !== ""
    readonly property string chosen: ports ? model.selectedPort : model.selected
    property string opened: ""             // the line that shows more
    property bool settled: false           // no movement while the window builds itself
    // Which services the search and the groups leave in, for the dots
    readonly property var lit: (ports ? model.services.map(s => s.id) : model.shown).reduce((all, id) => { all[id] = true; return all; }, {})

    function takeKeys(): void {
        search.release();
        list.forceActiveFocus();
    }

    function choose(id: string): void {
        if (root.ports)
            root.model.selectedPort = id;
        else
            root.model.selected = id;
    }

    function use(id: string): void {
        root.choose(id);
        root.opened = root.opened === id ? "" : id;
    }

    // The opened line comes into view when it has its height
    onOpenedChanged: if (opened) unfolded.restart()

    Timer {
        id: unfolded

        interval: 180
        onTriggered: list.show()
    }

    function find(id: string): void {
        root.model.goToService(id);
        root.opened = id;
        root.takeKeys();
    }

    function count(id: string): void {
        const m = root.model;
        m.kind = "";
        if (id === "ports" || id === "outside") {
            m.reach = id === "outside" && !(root.ports && m.reach === "outside") ? "outside" : "";
            m.page = "ports";
        } else {
            m.show = !root.ports && m.show === id ? "all" : id;
            m.page = "services";
        }
    }

    focus: true
    Component.onCompleted: list.forceActiveFocus()
    onLogOpenChanged: if (!logOpen) takeKeys()
    Keys.onPressed: event => {
        const m = root.model, ctrl = event.modifiers & Qt.ControlModifier;
        if (ctrl && event.key === Qt.Key_F) {
            if (root.logOpen)
                (log.item as Log).search();
            else
                search.focusInput();
        } else if (ctrl && (event.key === Qt.Key_1 || event.key === Qt.Key_2)) {
            m.closeLog();
            m.page = event.key === Qt.Key_1 ? "services" : "ports";
        } else if (ctrl && event.key === Qt.Key_L && m.current && !root.ports)
            m.openLog(m.selected);
        else if (event.key === Qt.Key_Escape && root.logOpen)
            m.closeLog();
        else if (event.key === Qt.Key_Escape && list.activeFocus)
            root.opened = "";
        else if (event.key === Qt.Key_Escape || event.key === Qt.Key_Down)
            root.takeKeys();
        else
            return;
        event.accepted = true;
    }

    // A jump from a port to its service and back opens the line it lands on
    Connections {
        target: root.model

        function onPageChanged(): void {
            const id = root.chosen;
            root.opened = id && (root.ports ? root.model.shownPorts : root.model.shown).includes(id) ? id : "";
            Qt.callLater(list.show);
        }

        function onQueryChanged(): void {
            if (search.text !== root.model.query)
                search.text = root.model.query;
        }

        function onCopied(what: string): void {
            notice.said = root.model.tr("Copied");
            gone.restart();
        }
    }

    Timer {
        running: root.model.ready && !root.settled
        interval: 300
        onTriggered: root.settled = true
    }

    Rectangle {
        anchors.fill: parent
        color: root.base
    }

    readonly property var figures: [
        { id: "running", word: root.model.tr("Running") },
        { id: "failed", word: root.model.tr("Failed") },
        { id: "ports", word: root.model.tr("Open ports") },
        { id: "outside", word: root.width < 480 ? root.model.tr("Outside") : root.model.tr("From outside") }
    ]

    function isCurrent(id: string): bool {
        return id === "ports" ? root.ports && model.reach === "" : id === "outside" ? root.ports && model.reach === "outside" : !root.ports && model.show === id;
    }

    // --- Left: the instrument ---
    Flickable {
        id: side

        visible: root.wide
        width: 304
        height: parent.height
        contentHeight: sideColumn.height + 48
        boundsBehavior: Flickable.StopAtBounds
        clip: true

        Column {
            id: sideColumn

            x: 24
            y: 24
            width: 256
            spacing: 20

            Loader {
                width: parent.width
                active: root.wide

                sourceComponent: Dots {
                    ui: root
                    onPicked: id => root.find(id)
                }
            }

            Rectangle {
                width: parent.width
                height: 1
                color: root.line
            }

            Grid {
                columns: 2
                columnSpacing: 24
                rowSpacing: 16

                Repeater {
                    model: root.figures

                    Figure {
                        required property var modelData

                        width: 116
                        ui: root
                        word: modelData.word
                        amount: root.model.summary[modelData.id]
                        alarm: modelData.id === "failed" && amount > 0
                        current: root.isCurrent(modelData.id)
                        onClicked: root.count(modelData.id)
                    }
                }
            }

            Rectangle {
                width: parent.width
                height: 1
                color: root.line
            }

            Kinds {
                width: parent.width
                ui: root
                upright: true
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

    // --- Right: the list ---
    Item {
        id: main

        x: root.wide ? side.width + 1 : 0
        width: parent.width - x
        height: parent.height

        // In a narrow window the numbers stand on top
        Row {
            id: band

            visible: !root.wide
            x: 24
            y: 16
            width: parent.width - 48
            height: visible ? 66 : 0

            Repeater {
                model: root.wide ? [] : root.figures

                Figure {
                    required property var modelData

                    width: band.width / 4
                    ui: root
                    size: 34
                    word: modelData.word
                    amount: root.model.summary[modelData.id]
                    alarm: modelData.id === "failed" && amount > 0
                    current: root.isCurrent(modelData.id)
                    onClicked: root.count(modelData.id)
                }
            }
        }

        Row {
            id: pages

            x: 24
            y: root.wide ? 20 : band.y + band.height + 14
            spacing: 24

            Repeater {
                model: ["services", "ports"]

                Tag {
                    required property string modelData

                    ui: root
                    dots: true
                    text: modelData === "services" ? root.model.tr("Services") : root.model.tr("Ports")
                    current: root.model.page === modelData
                    onClicked: {
                        root.model.page = modelData;
                        root.model.reach = "";
                        root.model.show = "all";
                    }
                }
            }
        }

        Parts.Field {
            id: search

            x: parent.width - width - 24
            y: pages.y
            width: Math.min(260, parent.width - pages.width - 72)
            ui: root
            placeholder: root.model.tr("Search")
            Accessible.role: Accessible.EditableText
            Accessible.name: placeholder
            onEdited: value => root.model.query = value
            onAccepted: root.takeKeys()
        }

        Flickable {
            id: strip

            visible: !root.wide && !root.ports
            x: 24
            y: pages.y + 44
            width: parent.width - 48
            height: visible ? 32 : 0
            contentWidth: kinds.width
            boundsBehavior: Flickable.StopAtBounds
            flickableDirection: Flickable.HorizontalFlick
            clip: true

            Kinds {
                id: kinds

                ui: root
            }
        }

        Flow {
            id: order

            readonly property var m: root.model
            readonly property string by: root.ports ? m.portSort : m.sortBy

            x: 24
            y: (strip.visible ? strip.y + strip.height : pages.y + 34) + 12
            width: parent.width - 48
            spacing: 18

            Repeater {
                model: root.ports ? [["port", order.m.tr("Number")], ["name", order.m.tr("Name")], ["program", order.m.tr("Program")], ["reach", order.m.tr("Reach")]] : [["state", order.m.tr("Status")], ["name", order.m.tr("Name")], ["cpu", order.m.tr("CPU")], ["memory", order.m.tr("Memory")], ["since", order.m.tr("Newest")], ["boot", order.m.tr("Start")]]

                Tag {
                    required property var modelData

                    ui: root
                    text: modelData[1]
                    current: order.by === modelData[0]
                    mark: current ? root.model.descending ? "↑" : "↓" : ""
                    Accessible.name: root.model.tr("Sort by %1").arg(text)
                    onClicked: root.model.sort(modelData[0])
                }
            }
        }

        Rectangle {
            id: rule

            x: 24
            y: order.y + order.height + 10
            width: parent.width - 48
            height: 1
            color: root.line
        }

        ListView {
            id: list

            readonly property var ids: {
                const m = root.model;
                if (root.ports)
                    return m.shownPorts;
                const bad = [], pinned = [], rest = [];
                for (const id of m.shown) {
                    const s = m.serviceById[id];
                    if (s)
                        (m.inTrouble(s) ? bad : s.pinned ? pinned : rest).push(id);
                }
                if (!bad.length && !pinned.length)
                    return rest;
                const part = (title, list) => list.length ? [`#${title}`, ...list] : [];
                return [...part(m.tr("Needs attention"), bad), ...part(m.tr("Favorites"), pinned), ...part(m.tr("Everything else"), rest)];
            }

            function show(): void {
                const at = ids.indexOf(root.chosen);
                if (at >= 0)
                    positionViewAtIndex(at, ListView.Contain);
            }

            property bool keyed: false

            x: 10
            anchors.top: rule.bottom
            anchors.bottom: parent.bottom
            width: parent.width - 18
            topMargin: 6
            bottomMargin: 16
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            activeFocusOnTab: true
            Accessible.role: Accessible.List
            Accessible.name: root.ports ? root.model.tr("Open ports") : root.model.tr("Services")
            ScrollBar.vertical: Parts.Bar {
                ui: root
            }
            model: ScriptModel {
                values: list.ids
            }
            Keys.onPressed: event => {
                const page = Math.max(1, Math.floor(height / 56) - 1);
                const step = ({ [Qt.Key_Down]: 1, [Qt.Key_Up]: -1, [Qt.Key_PageDown]: page, [Qt.Key_PageUp]: -page, [Qt.Key_End]: 100000, [Qt.Key_Home]: -100000 })[event.key];
                if (step !== undefined && !event.modifiers) {
                    keyed = true;
                    root.model.move(step);
                    Qt.callLater(show);
                } else if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) && root.chosen) {
                    keyed = true;
                    root.use(root.chosen);
                } else
                    return;
                event.accepted = true;
            }

            delegate: Item {
                id: row

                required property string modelData
                required property int index
                readonly property bool heading: modelData.startsWith("#")
                readonly property bool open: root.opened === modelData
                readonly property bool current: root.chosen === modelData

                width: list.width - 10
                height: heading ? 40 : content.height + 1
                Accessible.role: heading ? Accessible.Heading : Accessible.ListItem
                Accessible.name: {
                    if (heading)
                        return modelData.slice(1);
                    const s = root.model.serviceById[modelData], p = root.model.portById[modelData];
                    return s ? `${s.name}, ${root.model.stateText(s)}` : p ? `${p.port} ${p.name}, ${root.model.reachText(p)}` : "";
                }
                Accessible.selected: current
                Accessible.onPressAction: if (!heading) root.use(modelData)

                Parts.Words {
                    visible: row.heading
                    x: 14
                    y: 18
                    ui: root
                    size: 11
                    mono: true
                    color: root.dim
                    font.capitalization: Font.AllUppercase
                    font.letterSpacing: 0.6
                    text: row.heading ? row.modelData.slice(1) : ""
                }

                HoverHandler {
                    id: over

                    enabled: !row.heading
                }

                Rectangle {
                    visible: !row.heading
                    width: parent.width
                    height: parent.height - 1
                    radius: 16
                    color: row.open ? root.card : over.hovered ? root.hover : "transparent"
                    border.width: row.current && list.activeFocus && list.keyed || row.open ? 1 : 0
                    border.color: row.current && list.activeFocus && list.keyed ? root.text : root.line
                }

                Loader {
                    id: content

                    width: parent.width
                    active: !row.heading
                    sourceComponent: root.model.portById[row.modelData] || root.ports ? portRow : serviceRow
                }

                Component {
                    id: serviceRow

                    ServiceRow {
                        ui: root
                        width: row.width
                        ident: row.modelData
                        open: row.open
                        onUsed: {
                            list.keyed = false;
                            list.forceActiveFocus();
                            root.use(row.modelData);
                        }
                    }
                }

                Component {
                    id: portRow

                    PortRow {
                        ui: root
                        width: row.width
                        ident: row.modelData
                        open: row.open
                        onUsed: {
                            list.keyed = false;
                            list.forceActiveFocus();
                            root.use(row.modelData);
                        }
                    }
                }
            }
        }

        // --- Nothing to show ---
        Column {
            visible: list.count === 0
            anchors.centerIn: list
            width: Math.min(360, parent.width - 48)
            spacing: 16

            Parts.Digits {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                ui: root
                size: 40
                color: root.dim
                text: root.model.ready ? "0" : "..."
            }

            Parts.Words {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                ui: root
                color: root.dim
                text: {
                    const m = root.model;
                    if (!m.ready)
                        return m.tr("Reading the services...");
                    if (m.query)
                        return m.tr("Nothing here is called \"%1\".").arg(m.query);
                    if (root.ports)
                        return m.reach === "outside" ? m.tr("No port can be reached from outside.") : m.tr("No program listens on a port.");
                    return m.show === "failed" ? m.tr("Everything is fine. No service has failed.") : m.tr("There are no services to show.");
                }
            }

            Key {
                visible: root.model.ready && (root.model.query !== "" || root.model.kind !== "" || root.model.show !== "all" || root.model.reach !== "")
                anchors.horizontalCenter: parent.horizontalCenter
                ui: root
                text: root.model.tr("Show everything")
                onClicked: {
                    root.model.query = root.model.kind = root.model.reach = "";
                    root.model.show = "all";
                }
            }
        }
    }

    Loader {
        id: log

        anchors.fill: parent
        active: root.logOpen
        onLoaded: (item as Item).forceActiveFocus()

        sourceComponent: Log {
            ui: root
        }
    }

    // --- What went wrong, and "copied" ---
    Rectangle {
        id: notice

        property string said: ""
        readonly property bool wrong: root.model.error !== ""

        visible: wrong || said !== ""
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 20
        width: Math.min(noticeWords.implicitWidth + (wrong ? 58 + close.width : 44), parent.width - 32)
        height: noticeWords.height + 24
        radius: 20
        color: root.text
        Accessible.role: Accessible.AlertMessage
        Accessible.name: noticeWords.text

        Timer {
            id: gone

            interval: 1800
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

        Parts.Words {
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

        Parts.Words {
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

    Ask {
        anchors.fill: parent
        ui: root
        onDone: root.takeKeys()
    }
}
