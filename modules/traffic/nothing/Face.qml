pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls.Basic
import Quickshell
import "parts" as Parts
import "parts/parts" as Dots

Parts.Skin {
    id: root

    readonly property alias whole: form.whole
    property string opened: ""
    property bool settled: false

    readonly property string navCurrent: model.filter !== "all" ? `filter:${model.filter}` : model.viewMode
    readonly property var names: [
        { id: "apps", word: root.model.tr("By App"), mark: root.model.apps.length ? String(root.model.apps.length) : "" },
        { id: "connections", word: root.model.tr("Connections"), mark: root.model.connections.length ? String(root.model.connections.length) : "" },
        ...root.model.filters.filter(f => f.id !== "all").map(f => ({
            id: `filter:${f.id}`,
            word: f.name,
            mark: f.count > 0 ? String(f.count) : ""
        }))
    ]

    readonly property var shownMap: model.shown.reduce((acc, id) => {
        acc[id] = true;
        return acc;
    }, {})

    Binding {
        target: root.model
        property: "lineOpen"
        value: root.opened !== ""
        Component.onDestruction: if (root.model) root.model.lineOpen = false
    }

    function takeKeys(): void {
        search.release();
        list.forceActiveFocus();
    }

    function use(id: string): void {
        root.settled = true;
        root.model.choose(id);
        root.opened = root.opened === id ? "" : id;
    }

    function jumpToConnection(connId: string): void {
        root.settled = true;
        root.model.inspectConnection(connId);
        root.opened = connId;
        Qt.callLater(list.show);
        root.takeKeys();
    }

    function jumpToApp(appKey: string): void {
        root.settled = true;
        root.model.inspectApp(appKey);
        root.opened = appKey;
        Qt.callLater(list.show);
        root.takeKeys();
    }

    focus: true
    Component.onCompleted: form.names.forceActiveFocus()

    Keys.onPressed: event => {
        const m = root.model, ctrl = event.modifiers & Qt.ControlModifier;
        if (ctrl && event.key === Qt.Key_F)
            search.focusInput();
        else if (ctrl && event.key === Qt.Key_1)
            m.setView("apps");
        else if (ctrl && event.key === Qt.Key_2)
            m.setView("connections");
        else if (ctrl && event.key === Qt.Key_P)
            m.togglePause();
        else if (ctrl && event.key === Qt.Key_C && m.chosen)
            m.copyDetails(m.chosen);
        else if (event.key === Qt.Key_Escape && root.opened !== "")
            root.opened = "";
        else if (event.key === Qt.Key_Escape && m.query !== "")
            m.query = "";
        else if (event.key === Qt.Key_Escape)
            root.look.frame.askClose();
        else if (event.key === Qt.Key_Down)
            root.takeKeys();
        else if (form.typed(event))
            search.begin(event.text);
        else
            return;
        event.accepted = true;
    }

    Connections {
        target: root.model

        function onQueryChanged(): void {
            if (search.text !== root.model.query)
                search.text = root.model.query;
        }
    }

    Dots.Form {
        id: form

        anchors.fill: parent
        ui: root
        win: root.look.frame
        tr: text => root.model.tr(text)
        entries: root.names
        current: root.navCurrent
        headline: root.model.paused
            ? `${root.model.tr("Network Traffic")} · ${root.model.tr("Paused")}`
            : (root.model.appsShown ? root.model.tr("Traffic by Program") : root.model.tr("Outbound Connections"))
        deep: root.opened !== ""
        onPicked: id => {
            if (id === "apps" || id === "connections") {
                root.model.setView(id);
                root.model.setFilter("all");
            } else if (id.startsWith("filter:")) {
                root.model.setFilter(id.slice(7));
            }
            root.opened = "";
        }
        onEntered: root.takeKeys()
        onSearchAsked: search.focusInput()
        onBackAsked: {
            if (root.opened !== "")
                root.opened = "";
            else
                root.look.frame.askClose();
        }

        tools: [
            Dots.Field {
                id: search

                width: 240
                ui: root
                placeholder: root.model.tr("Search")
                Accessible.role: Accessible.EditableText
                Accessible.name: placeholder
                onEdited: value => root.model.query = value
                onAccepted: root.takeKeys()
            },
            Dots.Key {
                ui: root
                enabled: root.model.historyCount > 0
                text: root.model.tr("Clear")
                onClicked: root.model.clearHistory()
            },
            Dots.Key {
                ui: root
                current: root.model.paused
                text: root.model.paused ? root.model.tr("Resume") : root.model.tr("Pause")
                onClicked: root.model.togglePause()
            }
        ]

        Flow {
            id: matrixDots

            width: parent.width
            spacing: 6

            Repeater {
                model: ScriptModel {
                    values: (root.model.appsShown ? root.model.apps : root.model.connections).slice(0, 96).map(x => x.id)
                }

                Rectangle {
                    id: dotCell

                    required property string modelData
                    readonly property var item: root.model.itemOf(modelData)
                    readonly property bool alert: item !== null && root.model.isAlertCategory(item.category)
                    readonly property bool lit: Boolean(root.shownMap[modelData])

                    width: 8
                    height: 8
                    radius: 4
                    color: !lit ? root.dotOff : alert ? root.red : item?.active ? root.text : root.dim
                    opacity: root.opened === modelData ? 1 : lit ? 0.9 : 0.35

                    MouseArea {
                        anchors.fill: parent
                        anchors.margins: -3
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root.settled = true;
                            if (!dotCell.lit)
                                root.model.showEverything();
                            root.model.choose(dotCell.modelData);
                            root.opened = dotCell.modelData;
                            Qt.callLater(list.show);
                            root.takeKeys();
                        }
                    }
                }
            }
        }

        Row {
            id: band

            y: (matrixDots.height > 0 ? matrixDots.height + 14 : 0)
            width: parent.width

            Repeater {
                model: root.model.figures

                Parts.Figure {
                    required property var modelData
                    readonly property int countVal: root.model.summary[modelData.id] ?? 0

                    width: band.width / 5
                    ui: root
                    size: band.width >= 660 ? 44 : 34
                    word: modelData.name
                    amount: countVal
                    alarm: (modelData.id === "telemetryCount" || modelData.id === "unencryptedCount") && countVal > 0
                    current: root.model.isFigure(modelData.id)
                    onClicked: root.model.pickFigure(modelData.id)
                }
            }
        }

        Flow {
            id: filterAndSort

            y: band.y + band.height + 18
            width: parent.width
            spacing: 16

            Parts.Tag {
                ui: root
                text: root.model.appsShown ? root.model.tr("View: By App") : root.model.tr("View: All Connections")
                current: true
                onClicked: root.model.setView(root.model.appsShown ? "connections" : "apps")
            }

            Repeater {
                model: root.model.orders

                Parts.Tag {
                    required property var modelData

                    ui: root
                    text: modelData[1]
                    current: root.model.sortBy === modelData[0]
                    mark: current ? (root.model.descending ? "↑" : "↓") : ""
                    Accessible.name: root.model.tr("Sort by %1").arg(text)
                    onClicked: root.model.sort(modelData[0])
                }
            }
        }

        Rectangle {
            id: rule

            y: filterAndSort.y + filterAndSort.height + 10
            width: parent.width
            height: 1
            color: root.line
        }

        ListView {
            id: list

            function show(): void {
                const at = root.model.shown.indexOf(root.model.chosen);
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
            Accessible.name: root.model.tr("Network Traffic")
            ScrollBar.vertical: Dots.Bar {
                ui: root
            }
            model: ScriptModel {
                values: root.model.shown
            }
            Keys.onPressed: event => {
                const page = Math.max(1, Math.floor(height / 56) - 1);
                const step = ({
                    [Qt.Key_Down]: 1,
                    [Qt.Key_Up]: -1,
                    [Qt.Key_PageDown]: page,
                    [Qt.Key_PageUp]: -page,
                    [Qt.Key_End]: 100000,
                    [Qt.Key_Home]: -100000
                })[event.key];
                if (step !== undefined && !event.modifiers) {
                    keyed = true;
                    root.model.move(step);
                    Qt.callLater(show);
                } else if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) && root.model.chosen) {
                    keyed = true;
                    root.use(root.model.chosen);
                } else {
                    return;
                }
                event.accepted = true;
            }

            delegate: Item {
                id: rowWrap

                required property string modelData
                readonly property bool open: root.opened === modelData
                readonly property bool current: root.model.chosen === modelData

                width: list.width - 10
                height: trafficRow.height + 1
                onHeightChanged: if (open) Qt.callLater(list.show)
                Accessible.role: Accessible.ListItem
                Accessible.name: root.model.nameOf(modelData)
                Accessible.selected: current
                Accessible.onPressAction: root.use(modelData)

                HoverHandler {
                    id: over
                }

                Rectangle {
                    width: parent.width
                    height: parent.height - 1
                    radius: 16
                    color: rowWrap.open ? root.card : over.hovered ? root.hover : "transparent"
                    border.width: (rowWrap.current && list.activeFocus && list.keyed) || rowWrap.open ? 1 : 0
                    border.color: rowWrap.current && list.activeFocus && list.keyed ? root.text : root.line
                }

                TrafficRow {
                    id: trafficRow

                    width: parent.width
                    ui: root
                    ident: rowWrap.modelData
                    open: rowWrap.open
                    onUsed: {
                        list.keyed = false;
                        list.forceActiveFocus();
                        root.use(rowWrap.modelData);
                    }
                }
            }
        }

        Parts.Nobody {
            visible: root.model.shown.length === 0
            anchors.centerIn: list
            ui: root
            mark: root.model.ready ? "0" : "..."
            says: root.model.emptyText

            Dots.Key {
                visible: root.model.ready && root.model.narrowed
                anchors.horizontalCenter: parent.horizontalCenter
                ui: root
                text: root.model.tr("Show everything")
                onClicked: root.model.showEverything()
            }
        }

        over: [
            Parts.Notice {
                ui: root
            }
        ]
    }
}
