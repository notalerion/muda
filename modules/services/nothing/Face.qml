// SPDX-License-Identifier: GPL-3.0-or-later
// Services in the look of the nothing style: a dot for every service, four big numbers, and one quiet
// list whose lines open where they are. Red only for what has failed.
// model: ../Services.qml. look: ../Look.qml.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls.Basic
import Quickshell
import "parts" as Parts

Skin {
    id: root

    readonly property alias whole: form.whole
    readonly property bool ports: model.portsShown
    readonly property var names: [
        { id: "services", word: root.model.tr("Services"), mark: root.model.services.length ? String(root.model.services.length) : "" },
        { id: "ports", word: root.model.tr("Ports"), mark: root.model.summary.ports ? String(root.model.summary.ports) : "" },
        ...root.model.kinds.map(k => ({ id: k.id, word: root.model.kindNames[k.id], mark: String(k.count) }))
    ]

    readonly property bool logOpen: model.logId !== ""
    property string opened: ""             // the line that shows more
    property bool settled: false           // no movement while the window builds itself
    // Which services the search and the groups leave in, for the dots
    readonly property var lit: (ports ? model.services.map(s => s.id) : model.shown).reduce((all, id) => { all[id] = true; return all; }, {})

    function takeKeys(): void {
        search.release();
        list.forceActiveFocus();
    }

    function use(id: string): void {
        root.model.choose(id);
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

    focus: true
    Component.onCompleted: form.names.forceActiveFocus()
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
        else if (event.key === Qt.Key_Escape && root.opened)
            root.opened = "";
        else if (event.key === Qt.Key_Escape)
            root.look.frame.askClose();
        else if (event.key === Qt.Key_Down)
            root.takeKeys();
        else if (!root.logOpen && form.typed(event))
            search.begin(event.text);
        else
            return;
        event.accepted = true;
    }

    // A jump from a port to its service and back opens the line it lands on
    Connections {
        target: root.model

        function onPageChanged(): void {
            const id = root.model.chosen;
            root.opened = id && (root.ports ? root.model.shownPorts : root.model.shown).includes(id) ? id : "";
            Qt.callLater(list.show);
        }

        function onQueryChanged(): void {
            if (search.text !== root.model.query)
                search.text = root.model.query;
        }
    }

    Timer {
        running: root.model.ready && !root.settled
        interval: 300
        onTriggered: root.settled = true
    }

    Parts.Form {
        id: form

        anchors.fill: parent
        ui: root
        win: root.look.frame
        tr: text => root.model.tr(text)
        entries: root.names
        current: root.ports ? "ports" : root.model.kind || "services"
        headline: root.ports ? root.model.tr("Open ports") : root.model.tr("Services")
        deep: root.logOpen || root.opened !== ""
        onPicked: id => root.model.visit(id === "ports" ? id : "services", ["services", "ports"].includes(id) ? "" : id)
        onEntered: root.takeKeys()
        onSearchAsked: search.focusInput()
        onBackAsked: {
            if (root.logOpen)
                root.model.closeLog();
            else if (root.opened)
                root.opened = "";
            else
                root.look.frame.askClose();
        }

        tools: Parts.Field {
            id: search

            width: 260
            ui: root
            placeholder: root.model.tr("Search")
            Accessible.role: Accessible.EditableText
            Accessible.name: placeholder
            onEdited: value => root.model.query = value
            onAccepted: root.takeKeys()
        }

        Dots {
            id: dots

            width: parent.width
            ui: root
            onPicked: id => root.find(id)
        }

        Row {
            id: band

            y: dots.height + 12
            width: parent.width

            Repeater {
                model: root.model.figures

                Figure {
                    required property var modelData

                    width: band.width / 4
                    ui: root
                    word: modelData.name
                    amount: root.model.summary[modelData.id]
                    alarm: modelData.id === "failed" && amount > 0
                    current: root.model.isFigure(modelData.id)
                    onClicked: root.model.pickFigure(modelData.id)
                }
            }
        }

        Flow {
            id: order

            y: band.y + band.height + 20
            width: parent.width
            spacing: 18

            Repeater {
                model: root.model.orders

                Tag {
                    required property var modelData

                    ui: root
                    text: modelData[1]
                    current: root.model.order === modelData[0]
                    mark: current ? root.model.descending ? "↑" : "↓" : ""
                    Accessible.name: root.model.tr("Sort by %1").arg(text)
                    onClicked: root.model.sort(modelData[0])
                }
            }
        }

        Rectangle {
            id: rule

            y: order.y + order.height + 10
            width: parent.width
            height: 1
            color: root.line
        }

        ListView {
            id: list

            readonly property var ids: [].concat(...root.model.groups.map(g => g.title ? [`#${g.title}`, ...g.ids] : g.ids))

            function show(): void {
                const at = ids.indexOf(root.model.chosen);
                if (at >= 0)
                    positionViewAtIndex(at, ListView.Contain);
            }

            property bool keyed: false

            x: -14
            anchors.top: rule.bottom
            anchors.bottom: parent.bottom
            width: parent.width + 28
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
                } else if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) && root.model.chosen) {
                    keyed = true;
                    root.use(root.model.chosen);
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
                readonly property bool current: root.model.chosen === modelData

                function press(): void {
                    list.keyed = false;
                    list.forceActiveFocus();
                    root.use(row.modelData);
                }

                width: list.width - 10
                height: heading ? 40 : content.height + 1
                Accessible.role: heading ? Accessible.Heading : Accessible.ListItem
                Accessible.name: heading ? modelData.slice(1) : root.model.nameOf(modelData)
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
                        onUsed: row.press()
                    }
                }

                Component {
                    id: portRow

                    PortRow {
                        ui: root
                        width: row.width
                        ident: row.modelData
                        open: row.open
                        onUsed: row.press()
                    }
                }
            }
        }

        // --- Nothing to show ---
        Nobody {
            visible: list.count === 0
            anchors.centerIn: list
            ui: root
            mark: root.model.ready ? "0" : "..."
            says: root.model.emptyText

            Key {
                visible: root.model.ready && root.model.narrowed
                anchors.horizontalCenter: parent.horizontalCenter
                ui: root
                text: root.model.tr("Show everything")
                onClicked: root.model.showEverything()
            }
        }

        over: [
            Loader {
                id: log

                anchors.fill: parent
                active: root.logOpen
                onLoaded: (item as Item).forceActiveFocus()

                sourceComponent: Log {
                    ui: root
                }
            },
            Notice {
                ui: root
            },
            Ask {
                anchors.fill: parent
                ui: root
                onDone: root.takeKeys()
            }
        ]
    }
}
