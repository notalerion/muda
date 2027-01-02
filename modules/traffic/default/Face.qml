pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls.Basic
import Quickshell
import "parts" as Parts

FocusScope {
    id: face

    required property var model
    required property var look

    readonly property bool wide: width >= 840
    readonly property var filterIcons: ({
        all: "public",
        telemetry: "radar",
        background: "visibility_off",
        unencrypted: "no_encryption",
        local: "lan"
    })
    property string opened: ""
    property bool byKeys: false
    property bool keysUsed: false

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

    function group(id: string): string {
        const m = face.model, item = m.itemOf(id);
        if (!item)
            return "";
        if (m.isAlertCategory(item.category))
            return m.tr("Needs attention");
        if (m.isWarnCategory(item.category))
            return m.tr("Background activity");
        return m.tr("Standard & local");
    }

    readonly property var wanted: model.shown
    property var ids: []
    property var marks: ({})
    onWantedChanged: arrange()
    Component.onCompleted: arrange()

    function arrange(): void {
        const next = {}, listIds = face.wanted;
        let before = null;
        listIds.forEach((id, i) => {
            const grp = face.model.sortBy === "attention" ? face.group(id) : "";
            const first = i === 0 || grp !== before;
            next[id] = { heading: first ? grp : "", top: i === 0, first: first, last: true };
            if (!first)
                next[listIds[i - 1]].last = false;
            before = grp;
        });
        face.ids = listIds;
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

    function jumpToConnection(connId: string): void {
        face.model.inspectConnection(connId);
        face.opened = connId;
        Qt.callLater(face.show, connId);
    }

    function jumpToApp(appKey: string): void {
        face.model.inspectApp(appKey);
        face.opened = appKey;
        Qt.callLater(face.show, appKey);
    }

    Connections {
        target: face.model

        function onViewModeChanged(): void {
            Qt.callLater(face.toTop);
        }

        function onFilterChanged(): void {
            Qt.callLater(face.toTop);
        }

        function onQueryChanged(): void {
            Qt.callLater(face.toTop);
        }

        function onSortByChanged(): void {
            face.arrange();
            Qt.callLater(face.toTop);
        }
    }

    Keys.onPressed: event => {
        const m = face.model;
        const page = Math.max(1, Math.floor(list.height / 66) - 1);
        const step = ({
            [Qt.Key_Down]: 1,
            [Qt.Key_Up]: -1,
            [Qt.Key_PageDown]: page,
            [Qt.Key_PageUp]: -page,
            [Qt.Key_Home]: -100000,
            [Qt.Key_End]: 100000
        })[event.key];
        const at = m.chosen;
        if (event.modifiers & Qt.ControlModifier) {
            if (event.key === Qt.Key_F)
                (face.wide ? search : topSearch).take();
            else if (event.key === Qt.Key_1)
                m.setView("apps");
            else if (event.key === Qt.Key_2)
                m.setView("connections");
            else if (event.key === Qt.Key_P)
                m.togglePause();
            else if (event.key === Qt.Key_C && at)
                m.copyDetails(at);
            else
                return;
        } else if (step) {
            face.byKeys = face.keysUsed = true;
            m.move(step);
            Qt.callLater(face.show, m.chosen);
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

                Parts.Place {
                    look: face.look
                    first: true
                    icon: "apps"
                    text: face.model.tr("By App")
                    count: face.model.ready ? String(face.model.apps.length) : ""
                    chosen: face.model.appsShown
                    onClicked: face.model.setView("apps")
                }

                Parts.Place {
                    look: face.look
                    last: true
                    icon: "hub"
                    text: face.model.tr("All Connections")
                    count: face.model.ready ? String(face.model.connections.length) : ""
                    chosen: !face.model.appsShown
                    onClicked: face.model.setView("connections")
                }
            }

            Column {
                width: parent.width
                spacing: 2

                Parts.Words {
                    x: 12
                    bottomPadding: 6
                    look: face.look
                    strong: true
                    color: face.look.dim
                    text: face.model.tr("Categories")
                }

                Repeater {
                    model: face.model.filters

                    Parts.Place {
                        required property var modelData
                        required property int index

                        look: face.look
                        first: index === 0
                        last: index === face.model.filters.length - 1
                        icon: face.filterIcons[modelData.id] ?? "public"
                        text: modelData.name
                        count: face.model.ready ? String(modelData.count) : ""
                        chosen: face.model.filter === modelData.id
                        onClicked: face.model.setFilter(modelData.id)
                    }
                }
            }
        }
    }

    component Leave: Parts.Press {
        look: face.look
        icon: "close"
        says: face.model.tr("Close")
        onClicked: Qt.quit()
    }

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

                    Parts.Search {
                        id: topSearch

                        width: parent.width - 3 * 48 - 24
                        look: face.look
                        hint: face.model.tr("Search")
                        text: face.model.query
                        onEdited: value => face.model.query = value
                        onLeave: list.forceActiveFocus()
                    }

                    Parts.Press {
                        implicitHeight: 48
                        look: face.look
                        icon: "apps"
                        says: face.model.tr("By App")
                        tonal: true
                        chosen: face.model.appsShown
                        onClicked: face.model.setView("apps")
                    }

                    Parts.Press {
                        implicitHeight: 48
                        look: face.look
                        icon: "hub"
                        says: face.model.tr("All Connections")
                        tonal: true
                        chosen: !face.model.appsShown
                        onClicked: face.model.setView("connections")
                    }

                    Leave {
                        implicitHeight: 48
                    }
                }

                Row {
                    visible: face.wide
                    width: parent.width
                    spacing: 8

                    Parts.Words {
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.max(80, parent.width - topTools.width - 8)
                        look: face.look
                        font.pixelSize: 26
                        text: face.model.appsShown ? face.model.tr("Network Traffic") : face.model.tr("Outbound Connections")
                        Accessible.role: Accessible.Heading
                    }

                    Row {
                        id: topTools

                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 6

                        Parts.Press {
                            implicitHeight: 40
                            look: face.look
                            tonal: true
                            chosen: face.model.paused
                            icon: face.model.paused ? "play_arrow" : "pause"
                            text: face.model.paused ? face.model.tr("Resume") : face.model.tr("Pause")
                            onClicked: face.model.togglePause()
                        }

                        Parts.Press {
                            implicitHeight: 40
                            look: face.look
                            tonal: true
                            enabled: face.model.historyCount > 0
                            icon: "delete_sweep"
                            text: face.model.tr("Clear history")
                            onClicked: face.model.clearHistory()
                        }

                        Leave {}
                    }
                }

                Row {
                    id: tiles

                    readonly property real part: (width - 4 * spacing) / 5

                    width: parent.width
                    spacing: 8

                    Repeater {
                        model: face.model.figures

                        Parts.Tile {
                            required property var modelData
                            readonly property int countVal: face.model.summary[modelData.id] ?? 0

                            width: tiles.part
                            look: face.look
                            icon: ({
                                totalApps: "apps",
                                activeConnections: "hub",
                                telemetryCount: "radar",
                                backgroundCount: "visibility_off",
                                unencryptedCount: "no_encryption"
                            })[modelData.id] ?? "public"
                            count: countVal
                            text: modelData.name
                            alarm: (modelData.id === "telemetryCount" || modelData.id === "unencryptedCount") && countVal > 0
                            chosen: face.model.isFigure(modelData.id)
                            onClicked: face.model.pickFigure(modelData.id)
                        }
                    }
                }

                Item {
                    width: parent.width
                    height: 36

                    Flickable {
                        width: Math.min(contentWidth, Math.max(0, order.x - 8))
                        height: parent.height
                        contentWidth: chips.width
                        boundsBehavior: Flickable.StopAtBounds
                        clip: true

                        Row {
                            id: chips

                            spacing: 6

                            Repeater {
                                model: face.model.filters

                                Parts.Press {
                                    required property var modelData

                                    implicitHeight: 36
                                    look: face.look
                                    tonal: true
                                    chosen: face.model.filter === modelData.id
                                    icon: face.filterIcons[modelData.id] ?? ""
                                    text: `${modelData.name} (${modelData.count})`
                                    onClicked: face.model.setFilter(modelData.id)
                                }
                            }

                            Parts.Press {
                                visible: !face.wide
                                implicitHeight: 36
                                look: face.look
                                tonal: true
                                chosen: face.model.paused
                                icon: face.model.paused ? "play_arrow" : "pause"
                                text: face.model.paused ? face.model.tr("Resume") : face.model.tr("Pause")
                                onClicked: face.model.togglePause()
                            }

                            Parts.Press {
                                visible: !face.wide && face.model.historyCount > 0
                                implicitHeight: 36
                                look: face.look
                                tonal: true
                                icon: "delete_sweep"
                                text: face.model.tr("Clear")
                                onClicked: face.model.clearHistory()
                            }
                        }
                    }

                    Parts.Press {
                        id: order

                        readonly property string name: face.model.orders.find(o => o[0] === face.model.sortBy)?.[1] ?? ""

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
                            onClosed: list.forceActiveFocus()

                            background: Rectangle {
                                radius: 20
                                color: face.look.tone("surfaceContainerHighest", "#31363a", "#e0e2ec")
                            }

                            contentItem: Column {
                                spacing: 2

                                Repeater {
                                    model: face.model.orders

                                    Parts.Press {
                                        required property var modelData

                                        width: parent.width
                                        look: face.look
                                        chosen: face.model.sortBy === modelData[0]
                                        icon: chosen ? (face.model.descending ? "arrow_upward" : "arrow_downward") : " "
                                        text: modelData[1]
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
                delegate: TrafficEntry {
                    id: entry

                    required property string modelData
                    readonly property var mark: face.marks[modelData] ?? { heading: "", top: false, first: false, last: false }

                    onHeightChanged: if (face.opened === modelData) Qt.callLater(face.show, modelData)
                    width: ListView.view.width
                    model: face.model
                    look: face.look
                    ident: modelData
                    foremost: mark.top
                    heading: mark.heading
                    first: mark.first
                    last: mark.last
                    chosen: face.keysUsed && list.activeFocus && face.model.chosen === ident
                    open: face.opened === ident
                    onClicked: face.toggle(ident, false)
                    onJumpConnection: connId => face.jumpToConnection(connId)
                    onJumpApp: appKey => face.jumpToApp(appKey)
                }

                ScrollBar.vertical: scroller
            }

            Parts.Scroller {
                id: scroller

                x: main.width + (face.wide ? 7 : 1)
                y: list.y
                height: list.height - 12
                orientation: Qt.Vertical
                look: face.look
            }

            Parts.Empty {
                anchors.fill: list
                visible: list.count === 0
                look: face.look
                icon: !face.model.ready ? "hourglass_top" : face.model.query ? "search_off" : ["telemetry", "unencrypted", "background"].includes(face.model.filter) ? "verified_user" : "hub"
                text: face.model.emptyText
            }

            Parts.Press {
                visible: list.count === 0 && face.model.ready && face.model.narrowed
                anchors.horizontalCenter: list.horizontalCenter
                y: list.y + list.height / 2 + 54
                implicitHeight: 36
                look: face.look
                tonal: true
                text: face.model.tr("Show everything")
                onClicked: face.model.showEverything()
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
    }
}
