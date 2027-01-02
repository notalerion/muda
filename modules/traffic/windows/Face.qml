pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls.Basic
import Quickshell
import "kit" as Kit
import "parts" as Parts

Parts.Skin {
    id: root

    readonly property color content: look.sheet
    readonly property color strip: look.content
    readonly property color card: look.card
    readonly property color cardStroke: look.shade("cardLine", "#1affffff", "#0f000000")

    readonly property bool roomy: width >= 1080
    property int navWish: -1
    readonly property bool navOpen: navWish < 0 ? roomy : navWish === 1
    readonly property bool navOver: navOpen && width < 900
    property bool paneWish: true
    property bool paneOver: false
    readonly property bool besides: sheet.width >= 820
    readonly property string chosen: model.shown.includes(model.chosen) ? model.chosen : ""

    readonly property var filterGlyphs: ({
        all: "everybody",
        telemetry: "failed",
        background: "services",
        unencrypted: "warning",
        local: "computer"
    })

    function takeKeys(): void {
        search.release();
        list.forceActiveFocus();
    }

    function showDetails(): void {
        if (root.besides)
            root.paneWish = true;
        else
            root.paneOver = true;
    }

    function menuEntries(id: string): var {
        if (!id)
            return [];
        const item = root.model.itemOf(id);
        const list = [
            { text: root.model.tr("Copy details"), act: () => root.model.copyDetails(id) },
            { text: id.startsWith("app:") ? root.model.tr("Copy destinations") : root.model.tr("Copy address"), act: () => root.model.copyDestination(id) }
        ];
        if (item?.exe)
            list.push({ text: root.model.tr("Copy binary path"), act: () => root.model.copyPath(id) });
        list.push(null);
        list.push({ text: root.model.tr("Inspect details"), act: () => root.showDetails() });
        return list;
    }

    function menuAt(item: var, x: real, y: real, entries: var): void {
        if (!entries.length)
            return;
        const at = item.mapToItem(root, x, y);
        menu.entries = entries;
        menu.popup(at.x, at.y);
    }

    focus: true
    Component.onCompleted: list.forceActiveFocus()

    Keys.onPressed: event => {
        const m = root.model, ctrl = event.modifiers & Qt.ControlModifier;
        if ((ctrl && event.key === Qt.Key_F) || event.key === Qt.Key_F3)
            search.focusInput();
        else if (ctrl && event.key === Qt.Key_1)
            m.setView("apps");
        else if (ctrl && event.key === Qt.Key_2)
            m.setView("connections");
        else if (ctrl && event.key === Qt.Key_P)
            m.togglePause();
        else if (ctrl && event.key === Qt.Key_C && root.chosen)
            m.copyDetails(root.chosen);
        else if (event.key === Qt.Key_Escape && root.navOver)
            root.navWish = 0;
        else if (event.key === Qt.Key_Escape && root.paneOver)
            root.paneOver = false;
        else if (event.key === Qt.Key_Escape && m.query !== "")
            m.query = "";
        else if (event.key === Qt.Key_Down)
            root.takeKeys();
        else
            return;
        event.accepted = true;
    }

    Parts.Mica {
        anchors.fill: parent
        ui: root
    }

    Kit.TitleBar {
        id: titleBar

        width: parent.width
        height: 48
        ui: root
        win: root.win
        tr: text => root.model.tr(text)
        close: () => root.win.askClose()

        Kit.ProgramPicture {
            x: 16
            anchors.verticalCenter: parent.verticalCenter
            source: root.win?.picture || Kit.Pictures.icon("preferences-system-network")
        }

        Kit.Words {
            visible: root.width >= 580
            x: 44
            anchors.verticalCenter: parent.verticalCenter
            ui: root
            text: root.model.tr("Network Traffic")
        }

        Parts.Field {
            id: search

            ui: root
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(390, parent.width - x - 154)
            x: Math.max(root.width >= 580 ? 156 : 44, Math.round((parent.width - 390) / 2))
            icon: "search"
            placeholder: root.model.appsShown ? root.model.tr("Search apps, domains and paths") : root.model.tr("Search domains, IPs, ports and apps")
            clearText: root.model.tr("Clear search")
            onEdited: value => root.model.query = value
            onAccepted: root.takeKeys()

            Connections {
                target: root.model

                function onQueryChanged(): void {
                    if (search.text !== root.model.query)
                        search.text = root.model.query;
                }
            }
        }
    }

    Rectangle {
        id: sheet

        x: root.navOpen && !root.navOver ? 224 : 48
        y: titleBar.height
        width: parent.width - x
        height: parent.height - y
        topLeftRadius: 8
        color: root.content

        Rectangle {
            id: commands

            width: parent.width
            height: 48
            topLeftRadius: 8
            color: root.strip

            Rectangle {
                id: viewSegment

                x: 14
                anchors.verticalCenter: parent.verticalCenter
                height: 32
                width: viewRow.width + 6
                radius: 6
                color: root.control
                border.width: 1
                border.color: root.cardStroke

                Row {
                    id: viewRow

                    x: 3
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 2

                    Repeater {
                        model: [
                            { id: "apps", label: root.model.tr("By App") },
                            { id: "connections", label: root.model.tr("All Connections") }
                        ]

                        Rectangle {
                            id: segBtn

                            required property var modelData
                            readonly property bool active: root.model.viewMode === modelData.id

                            height: 26
                            width: segText.implicitWidth + 24
                            radius: 4
                            color: active ? root.accentColor : segMouse.containsMouse ? root.hover : "transparent"
                            activeFocusOnTab: true
                            Accessible.role: Accessible.RadioButton
                            Accessible.name: modelData.label
                            Accessible.checked: active
                            Accessible.onPressAction: root.model.setView(modelData.id)
                            Keys.onSpacePressed: root.model.setView(modelData.id)
                            Keys.onReturnPressed: root.model.setView(modelData.id)

                            Kit.Words {
                                id: segText

                                anchors.centerIn: parent
                                ui: root
                                strong: segBtn.active
                                color: segBtn.active ? root.accentInk : root.text
                                text: segBtn.modelData.label
                            }

                            MouseArea {
                                id: segMouse

                                anchors.fill: parent
                                hoverEnabled: true
                                onClicked: root.model.setView(segBtn.modelData.id)
                            }
                        }
                    }
                }
            }

            Rectangle {
                visible: root.model.paused && commands.width >= 600
                anchors.left: viewSegment.right
                anchors.leftMargin: 10
                anchors.verticalCenter: parent.verticalCenter
                height: 24
                width: pausedWords.implicitWidth + 20
                radius: 12
                color: root.warnBack
                border.width: 1
                border.color: Qt.alpha(root.warn, 0.35)

                Kit.Words {
                    id: pausedWords

                    anchors.centerIn: parent
                    ui: root
                    size: 11
                    strong: true
                    color: root.warn
                    text: root.model.tr("Paused")
                }
            }

            Row {
                id: tools

                readonly property bool words: commands.width >= 720

                anchors.right: parent.right
                anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                spacing: 2

                Parts.PushButton {
                    ui: root
                    flat: true
                    bare: !tools.words
                    checked: root.model.paused
                    glyph: root.model.paused ? "play" : "stop"
                    text: root.model.paused ? root.model.tr("Resume") : root.model.tr("Pause")
                    hint: root.model.paused ? root.model.tr("Resume live monitoring") : root.model.tr("Freeze the list to inspect entries")
                    onClicked: root.model.togglePause()
                }

                Parts.PushButton {
                    ui: root
                    flat: true
                    bare: !tools.words
                    enabled: root.model.historyCount > 0
                    glyph: "restart"
                    text: root.model.tr("Clear history")
                    hint: root.model.tr("Remove closed connections from session memory")
                    onClicked: root.model.clearHistory()
                }

                Item {
                    width: 9
                    height: 28

                    Rectangle {
                        x: 4
                        width: 1
                        height: parent.height
                        color: root.line
                    }
                }

                Parts.PushButton {
                    ui: root
                    flat: true
                    bare: !tools.words
                    enabled: root.chosen !== ""
                    glyph: "copy"
                    text: root.model.tr("Copy")
                    onClicked: root.model.copyDetails(root.chosen)
                }

                Parts.PushButton {
                    ui: root
                    flat: true
                    bare: true
                    checked: root.besides ? root.paneWish : root.paneOver
                    enabled: root.chosen !== ""
                    glyph: "pane"
                    text: root.model.tr("Details")
                    onClicked: {
                        if (root.besides)
                            root.paneWish = !root.paneWish;
                        else
                            root.paneOver = !root.paneOver;
                    }
                }
            }

            Rectangle {
                anchors.bottom: parent.bottom
                width: parent.width
                height: 1
                color: root.line
            }
        }

        Item {
            id: listPage

            anchors.top: commands.bottom
            anchors.bottom: parent.bottom
            width: parent.width - (pane.shown && root.besides ? pane.width : 0)

            Row {
                id: summaryCards

                x: 16
                y: 12
                width: parent.width - 32
                spacing: 8

                Repeater {
                    model: root.model.figures

                    Parts.CardButton {
                        id: metricCard

                        required property var modelData
                        readonly property int amount: root.model.summary[modelData.id] ?? 0
                        readonly property bool danger: (modelData.id === "telemetryCount" || modelData.id === "unencryptedCount") && amount > 0
                        readonly property bool caution: modelData.id === "backgroundCount" && amount > 0
                        readonly property bool current: root.model.isFigure(modelData.id)

                        width: (summaryCards.width - 32) / 5
                        height: 60
                        ui: root
                        says: `${modelData.name}: ${amount}`
                        Accessible.checked: current
                        onClicked: root.model.pickFigure(modelData.id)

                        Parts.Glyph {
                            x: 14
                            visible: metricCard.width > 125
                            anchors.verticalCenter: parent.verticalCenter
                            ui: root
                            size: 18
                            name: ({
                                totalApps: "desktop",
                                activeConnections: "network",
                                telemetryCount: "failed",
                                backgroundCount: "services",
                                unencryptedCount: "warning"
                            })[metricCard.modelData.id] ?? "network"
                            color: metricCard.danger ? root.bad : metricCard.caution ? root.warn : metricCard.modelData.id === "activeConnections" ? root.good : root.accentColor
                        }

                        Column {
                            x: metricCard.width > 125 ? 44 : 12
                            width: parent.width - x - 8
                            anchors.verticalCenter: parent.verticalCenter

                            Kit.Words {
                                width: parent.width
                                ui: root
                                size: 20
                                strong: true
                                color: metricCard.danger ? root.bad : metricCard.caution ? root.warn : root.text
                                text: root.model.ready ? String(metricCard.amount) : "–"
                            }

                            Kit.Words {
                                width: parent.width
                                ui: root
                                size: 11
                                color: root.dim
                                text: metricCard.modelData.name
                            }
                        }

                        Rectangle {
                            visible: metricCard.current
                            anchors.horizontalCenter: parent.horizontalCenter
                            anchors.bottom: parent.bottom
                            width: 28
                            height: 3
                            radius: 1.5
                            color: root.accentColor
                        }
                    }
                }
            }

            Item {
                id: filterBar

                x: 16
                y: summaryCards.y + summaryCards.height + 10
                width: parent.width - 32
                height: 32

                Flickable {
                    width: Math.max(0, parent.width - sortButton.width - 8)
                    height: parent.height
                    contentWidth: pillsRow.width
                    boundsBehavior: Flickable.StopAtBounds
                    clip: true

                    Row {
                        id: pillsRow

                        spacing: 6

                        Repeater {
                            model: root.model.filters

                            Rectangle {
                                id: pill

                                required property var modelData
                                readonly property bool selected: root.model.filter === modelData.id
                                readonly property bool alertPill: (modelData.id === "telemetry" || modelData.id === "unencrypted") && modelData.count > 0

                                height: 30
                                width: pillRow.width + 20
                                radius: 15
                                color: selected ? root.accentColor : pillMouse.containsMouse ? root.controlHover : root.control
                                border.width: selected ? 0 : 1
                                border.color: alertPill ? Qt.alpha(root.bad, 0.45) : root.cardStroke
                                activeFocusOnTab: true
                                Accessible.role: Accessible.Button
                                Accessible.name: `${modelData.name} (${modelData.count})`
                                Accessible.checked: selected
                                Accessible.onPressAction: root.model.setFilter(modelData.id)
                                Keys.onSpacePressed: root.model.setFilter(modelData.id)
                                Keys.onReturnPressed: root.model.setFilter(modelData.id)

                                Row {
                                    id: pillRow

                                    anchors.centerIn: parent
                                    spacing: 6

                                    Kit.Words {
                                        anchors.verticalCenter: parent.verticalCenter
                                        ui: root
                                        strong: pill.selected
                                        color: pill.selected ? root.accentInk : pill.alertPill ? root.bad : root.text
                                        text: pill.modelData.name
                                    }

                                    Kit.Words {
                                        anchors.verticalCenter: parent.verticalCenter
                                        ui: root
                                        size: 11
                                        color: pill.selected ? Qt.alpha(root.accentInk, 0.85) : root.dim
                                        text: String(pill.modelData.count)
                                    }
                                }

                                MouseArea {
                                    id: pillMouse

                                    anchors.fill: parent
                                    hoverEnabled: true
                                    onClicked: root.model.setFilter(pill.modelData.id)
                                }
                            }
                        }
                    }
                }

                Parts.PushButton {
                    id: sortButton

                    readonly property string currentOrder: root.model.orders.find(o => o[0] === root.model.sortBy)?.[1] ?? ""

                    anchors.right: parent.right
                    height: 30
                    ui: root
                    flat: true
                    text: `${root.model.tr("Sort")}: ${currentOrder} ${root.model.descending ? "↑" : "↓"}`
                    onClicked: {
                        const entries = root.model.orders.map(o => ({
                            text: o[1],
                            checked: root.model.sortBy === o[0],
                            act: () => root.model.sort(o[0])
                        }));
                        root.menuAt(sortButton, Math.max(0, sortButton.width - 180), sortButton.height + 4, entries);
                    }
                }
            }

            Rectangle {
                y: filterBar.y + filterBar.height + 8
                width: parent.width
                height: 1
                color: root.line
            }

            ListView {
                id: list

                function keepVisible(): void {
                    const idx = root.model.shown.indexOf(root.chosen);
                    if (idx >= 0)
                        positionViewAtIndex(idx, ListView.Contain);
                }

                y: filterBar.y + filterBar.height + 9
                width: parent.width
                height: parent.height - y
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                activeFocusOnTab: true
                Accessible.role: Accessible.List
                Accessible.name: root.model.tr("Network Traffic")
                ScrollBar.vertical: Kit.Bar {
                    ui: root
                }
                model: ScriptModel {
                    values: root.model.shown
                }
                Keys.onPressed: event => {
                    const page = Math.max(1, Math.floor(height / 54) - 1);
                    const step = ({
                        [Qt.Key_Down]: 1,
                        [Qt.Key_Up]: -1,
                        [Qt.Key_PageDown]: page,
                        [Qt.Key_PageUp]: -page,
                        [Qt.Key_Home]: -100000,
                        [Qt.Key_End]: 100000
                    })[event.key];
                    if (step !== undefined && !event.modifiers) {
                        root.model.move(step);
                        Qt.callLater(keepVisible);
                    } else if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) && root.chosen) {
                        root.showDetails();
                    } else {
                        return;
                    }
                    event.accepted = true;
                }

                delegate: Rectangle {
                    id: row

                    required property string modelData
                    readonly property bool isApp: modelData.startsWith("app:")
                    readonly property var item: root.model.itemOf(modelData)
                    readonly property bool selected: root.chosen === modelData
                    readonly property bool alert: item !== null && root.model.isAlertCategory(item.category)
                    readonly property bool warn: item !== null && root.model.isWarnCategory(item.category)

                    width: list.width - 6
                    height: 54
                    x: 3
                    radius: 4
                    color: selected ? root.selection : rowMouse.pressed ? root.pressed : rowMouse.containsMouse ? root.hover : "transparent"
                    border.width: selected && list.activeFocus ? 1 : 0
                    border.color: root.accentColor
                    Accessible.role: Accessible.ListItem
                    Accessible.name: root.model.nameOf(modelData)
                    Accessible.selected: selected
                    Accessible.onPressAction: root.model.choose(modelData)

                    Rectangle {
                        visible: row.selected
                        x: 2
                        anchors.verticalCenter: parent.verticalCenter
                        width: 3
                        height: 22
                        radius: 1.5
                        color: root.accentColor
                    }

                    Kit.ProgramPicture {
                        x: 16
                        anchors.verticalCenter: parent.verticalCenter
                        width: 22
                        height: 22
                        opacity: row.item?.active ? 1 : 0.6
                        source: row.item ? root.model.pictureOf(row.item) : ""
                    }

                    Rectangle {
                        x: 31
                        y: 31
                        width: 8
                        height: 8
                        radius: 4
                        color: row.item?.active ? root.good : root.off
                        border.width: 1.5
                        border.color: root.content
                    }

                    Column {
                        x: 48
                        width: Math.max(80, badge.x - x - 12)
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 2

                        Kit.Words {
                            width: parent.width
                            ui: root
                            size: 13
                            strong: true
                            text: !row.item ? "" : row.isApp ? row.item.name : row.item.destination
                        }

                        Kit.Words {
                            width: parent.width
                            ui: root
                            size: 11
                            color: root.dim
                            elide: Text.ElideRight
                            text: !row.item ? "" : row.isApp ? row.item.headline : `${row.item.appName} · ${row.item.remoteIp}:${row.item.remotePort} · ${row.item.networkType}`
                        }
                    }

                    Rectangle {
                        id: badge

                        anchors.right: metaCol.left
                        anchors.rightMargin: 14
                        anchors.verticalCenter: parent.verticalCenter
                        visible: list.width >= 430
                        height: 22
                        width: badgeRow.width + 18
                        radius: 11
                        color: row.alert ? root.badBack : row.warn ? root.warnBack : root.control
                        border.width: 1
                        border.color: row.alert ? Qt.alpha(root.bad, 0.35) : row.warn ? Qt.alpha(root.warn, 0.35) : root.cardStroke

                        Row {
                            id: badgeRow

                            anchors.centerIn: parent
                            spacing: 5

                            Parts.Glyph {
                                visible: row.alert || row.warn
                                anchors.verticalCenter: parent.verticalCenter
                                ui: root
                                size: 12
                                name: row.alert ? "failed" : "warning"
                                color: row.alert ? root.bad : root.warn
                            }

                            Kit.Words {
                                anchors.verticalCenter: parent.verticalCenter
                                ui: root
                                size: 11
                                strong: row.alert || row.warn
                                color: row.alert ? root.bad : row.warn ? root.warn : root.dim
                                text: row.item ? root.model.categoryLabel(row.item.category) : ""
                            }
                        }
                    }

                    Column {
                        id: metaCol

                        anchors.right: parent.right
                        anchors.rightMargin: 16
                        anchors.verticalCenter: parent.verticalCenter
                        width: list.width >= 540 ? 96 : 64

                        Kit.Words {
                            width: parent.width
                            horizontalAlignment: Text.AlignRight
                            ui: root
                            size: 12
                            strong: true
                            text: !row.item ? "" : row.isApp ? String(row.item.activeConnections || row.item.totalConnections) : row.item.proto
                        }

                        Kit.Words {
                            width: parent.width
                            horizontalAlignment: Text.AlignRight
                            ui: root
                            size: 11
                            color: root.dim
                            text: !row.item ? "" : row.isApp ? (row.item.activeConnections > 0 ? root.model.tr("active") : root.model.tr("recent")) : root.model.statusText(row.item)
                        }
                    }

                    Rectangle {
                        anchors.bottom: parent.bottom
                        x: 48
                        width: parent.width - 56
                        height: 1
                        color: Qt.alpha(root.line, 0.5)
                    }

                    MouseArea {
                        id: rowMouse

                        anchors.fill: parent
                        hoverEnabled: true
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        onClicked: mouse => {
                            list.forceActiveFocus();
                            root.model.choose(row.modelData);
                            if (mouse.button === Qt.RightButton)
                                root.menuAt(row, mouse.x, mouse.y, root.menuEntries(row.modelData));
                        }
                        onDoubleClicked: root.showDetails()
                    }
                }
            }

            Column {
                visible: root.model.shown.length === 0
                anchors.horizontalCenter: list.horizontalCenter
                y: list.y + Math.max(48, (list.height - height) / 2)
                width: Math.min(420, parent.width - 48)
                spacing: 10

                Parts.Glyph {
                    anchors.horizontalCenter: parent.horizontalCenter
                    ui: root
                    size: 36
                    name: !root.model.ready ? "network" : root.model.query !== "" ? "search" : ["telemetry", "unencrypted", "background"].includes(root.model.filter) ? "running" : "network"
                    color: name === "running" ? root.good : root.off
                }

                Kit.Words {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.Wrap
                    ui: root
                    size: 14
                    color: root.dim
                    text: root.model.emptyText
                }

                Parts.PushButton {
                    visible: root.model.ready && root.model.narrowed
                    anchors.horizontalCenter: parent.horizontalCenter
                    ui: root
                    text: root.model.tr("Show everything")
                    onClicked: root.model.showEverything()
                }
            }
        }

        Rectangle {
            visible: pane.shown && !root.besides
            anchors.fill: listPage
            color: root.dark ? "#4d000000" : "#33000000"

            MouseArea {
                anchors.fill: parent
                hoverEnabled: true
                onWheel: wheel => wheel.accepted = true
                onClicked: root.paneOver = false
            }
        }

        Inspector {
            id: pane

            readonly property bool shown: root.chosen !== "" && (root.besides ? root.paneWish : root.paneOver)

            visible: shown
            anchors.right: parent.right
            anchors.top: commands.bottom
            anchors.bottom: parent.bottom
            width: Math.min(340, sheet.width)
            ui: root
            closable: true
            onClosed: {
                if (root.besides)
                    root.paneWish = false;
                else
                    root.paneOver = false;
                root.takeKeys();
            }
        }

        Parts.Notice {
            ui: root
        }
    }

    MouseArea {
        anchors.fill: parent
        visible: root.navOver
        onClicked: root.navWish = 0
    }

    Rectangle {
        id: nav

        y: titleBar.height
        width: root.navOpen ? 224 : 48
        height: parent.height - y
        topRightRadius: root.navOver ? 8 : 0
        color: root.navOver ? root.menu : "transparent"
        border.width: root.navOver ? 1 : 0
        border.color: root.stroke
        clip: true

        component NavButton: Rectangle {
            id: navBtn

            property string glyph: ""
            property string label: ""
            property int amount: -1
            property bool current: false
            property bool alert: false
            signal clicked

            x: 4
            width: nav.width - 8
            height: 36
            radius: 4
            color: navMouse.pressed ? root.pressed : current || navMouse.containsMouse ? root.hover : "transparent"
            border.width: activeFocus ? 2 : 0
            border.color: root.text
            activeFocusOnTab: true
            Accessible.role: Accessible.Button
            Accessible.name: amount >= 0 ? `${label}, ${amount}` : label
            Accessible.selected: current
            Accessible.onPressAction: clicked()
            Keys.onSpacePressed: clicked()
            Keys.onReturnPressed: clicked()

            Rectangle {
                visible: navBtn.current
                anchors.verticalCenter: parent.verticalCenter
                width: 3
                height: navMouse.pressed ? 10 : 16
                radius: 1.5
                color: root.accentColor
            }

            Parts.Glyph {
                x: 12
                anchors.verticalCenter: parent.verticalCenter
                ui: root
                name: navBtn.glyph
                color: navBtn.alert ? root.bad : root.text
            }

            Kit.Words {
                visible: root.navOpen
                x: 44
                width: parent.width - x - 40
                anchors.verticalCenter: parent.verticalCenter
                ui: root
                size: 14
                text: navBtn.label
            }

            Kit.Words {
                visible: root.navOpen && navBtn.amount >= 0
                anchors.right: parent.right
                anchors.rightMargin: 12
                anchors.verticalCenter: parent.verticalCenter
                ui: root
                strong: navBtn.alert
                color: navBtn.alert ? root.bad : root.dim
                text: String(navBtn.amount)
            }

            MouseArea {
                id: navMouse

                anchors.fill: parent
                hoverEnabled: true
                onClicked: navBtn.clicked()
            }

            Kit.Hint {
                ui: root
                text: navBtn.label
                shown: navMouse.containsMouse && !root.navOpen
                side: true
            }
        }

        Column {
            y: 4
            width: parent.width
            spacing: 4

            NavButton {
                width: 40
                glyph: "menu"
                label: root.navOpen ? root.model.tr("Close navigation") : root.model.tr("Open navigation")
                onClicked: root.navWish = root.navOpen ? 0 : 1
            }

            NavButton {
                glyph: "desktop"
                label: root.model.tr("By App")
                amount: root.model.apps.length
                current: root.model.appsShown && root.model.filter === "all"
                onClicked: {
                    root.model.setView("apps");
                    root.model.setFilter("all");
                    if (root.navOver)
                        root.navWish = 0;
                }
            }

            NavButton {
                glyph: "network"
                label: root.model.tr("All Connections")
                amount: root.model.connections.length
                current: !root.model.appsShown && root.model.filter === "all"
                onClicked: {
                    root.model.setView("connections");
                    root.model.setFilter("all");
                    if (root.navOver)
                        root.navWish = 0;
                }
            }

            Item {
                width: parent.width
                height: 9

                Rectangle {
                    x: 12
                    y: 4
                    width: parent.width - 24
                    height: 1
                    color: root.look.shade("line", "#1affffff", "#14000000")
                }
            }

            Repeater {
                model: root.model.filters.filter(f => f.id !== "all")

                NavButton {
                    required property var modelData

                    glyph: root.filterGlyphs[modelData.id] ?? "network"
                    label: modelData.name
                    amount: modelData.count
                    current: root.model.filter === modelData.id
                    alert: (modelData.id === "telemetry" || modelData.id === "unencrypted") && modelData.count > 0
                    onClicked: {
                        root.model.setFilter(modelData.id);
                        if (root.navOver)
                            root.navWish = 0;
                    }
                }
            }
        }
    }

    Kit.Menu {
        id: menu

        parent: root
        focus: true
        ui: root
        onClosed: root.takeKeys()
    }
}
