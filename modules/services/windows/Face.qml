// SPDX-License-Identifier: GPL-3.0-or-later
// Services for the windows style: what services.msc would be next to Task Manager and Settings of
// Windows 11 24H2. Title bar 48 px with the search, rail 48 or 240 px, command bar 48 px, rows 28 px.
// model: ../Services.qml. look: ../Look.qml.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "../kit" as Kit

Skin {
    id: root

    readonly property color content: look.sheet
    readonly property color strip: look.content
    readonly property color card: look.card
    readonly property color cardStroke: dark ? "#1affffff" : "#0f000000"
    readonly property color line: Qt.alpha(look.text, 0.1)
    readonly property color selection: Qt.tint(look.content, Qt.alpha(look.accentColor, 0.14))
    readonly property color control: look.control
    readonly property color controlHover: Qt.tint(look.control, Qt.alpha(look.text, 0.03))
    readonly property color controlStroke: look.cardLine
    // Heat behind the numbers, as in Task Manager
    readonly property var heat: (dark ? [0.16, 0.34, 0.5, 0.66, 0.82] : [0.09, 0.22, 0.36, 0.5, 0.66]).map(a => {
        const c = Qt.color(root.dark ? "#0078d4" : "#4a5fc0"), b = root.content;
        return Qt.rgba(b.r + (c.r - b.r) * a, b.g + (c.g - b.g) * a, b.b + (c.b - b.b) * a, 1);
    })

    readonly property bool roomy: width >= 1080
    property int navWish: -1               // what the menu button said: 1 open, 0 closed
    readonly property bool navOpen: navWish < 0 ? roomy : navWish === 1
    readonly property bool navOver: navOpen && width < 900
    property bool paneWish: true           // beside the list
    property bool paneOver: false          // over the list, when there is no room beside it
    readonly property bool besides: sheet.width >= 860
    readonly property bool logOpen: (model?.logId ?? "") !== ""
    readonly property bool ports: model?.portsShown ?? false
    // What the buttons work on: never something the list does not show
    readonly property var service: !ports && model.shown.includes(model.selected) ? model.current : null
    readonly property var port: ports && model.shownPorts.includes(model.selectedPort) ? model.currentPort : null
    readonly property string chosen: service?.id ?? port?.id ?? ""
    readonly property bool working: Object.values(model?.busy ?? {}).some(w => w !== "pin")

    function pictureOf(s: var, large: bool): string {
        return Kit.Pictures.icon(s.icon) || Qt.resolvedUrl(large ? "icons/service-large.svg" : "icons/service.svg");
    }

    function takeKeys(): void {
        search.release();
        (root.logOpen ? log : table).forceActiveFocus();
    }

    // Startup types as Windows calls them
    function bootWord(s: var): string {
        return ({ on: model.tr("Automatic"), off: model.tr("Manual"), fixed: model.tr("On demand") })[s.boot] ?? "";
    }

    function cell(id: string, column: string): var {
        if (root.ports) {
            const p = model.portById[id];
            if (!p)
                return {};
            const texts = {
                port: () => ({ text: String(p.port) }),
                name: () => ({ text: p.name }),
                protocol: () => ({ text: p.protocol.toUpperCase() }),
                address: () => ({ text: model.addressText(p) }),
                program: () => ({ text: p.program }),
                service: () => ({ text: model.serviceById[p.service]?.name ?? "" }),
                reach: () => ({ text: model.reachText(p), glyph: p.reach, ink: p.reach === "everybody" ? root.warn : root.dim })
            };
            const f = texts[column];
            return f ? f() : {};
        }
        const s = model.serviceById[id];
        if (!s)
            return {};
        const texts = {
            name: () => ({ text: s.name, picture: root.pictureOf(s, false), badge: s.pinned ? "star-filled" : "" }),
            about: () => ({ text: s.about }),
            state: () => ({
                    text: model.stateText(s),
                    glyph: s.state === "failed" ? "failed" : s.state === "looping" ? "warning" : "",
                    color: s.state === "failed" ? root.bad : s.state === "looping" ? root.warn : s.state === "stopped" ? root.dim : root.text
                }),
            boot: () => ({ text: root.bootWord(s) }),
            cpu: () => ({ text: model.runs(s) ? model.percent(s.cpu) : "", heat: s.cpu >= 50 ? 4 : s.cpu >= 20 ? 3 : s.cpu >= 5 ? 2 : s.cpu >= 0.5 ? 1 : 0 }),
            memory: () => ({ text: model.size(s.memory), heat: s.memory >= 4e9 ? 4 : s.memory >= 1.5e9 ? 3 : s.memory >= 5e8 ? 2 : s.memory >= 1e8 ? 1 : 0 }),
            scope: () => ({ text: s.scope === "user" ? model.tr("You") : model.tr("System") })
        };
        const f = texts[column];
        return f ? f() : {};
    }

    readonly property var menuOf: root.ports ? ["web", "address", "", "service", "end", ""] : ["start", "stop", "restart", "", "boot", "pin", "", "log", "folder", "name", "clear", ""]

    function entries(): var {
        const m = root.model, id = root.chosen;
        if (!id)
            return [];
        const line = what => {
            const d = m.deed(id, what);
            return { text: d.on || ["boot", "pin"].includes(what) ? d.text : d.says, checked: d.on, off: d.off, act: d.run };
        };
        return [...root.menuOf.filter(what => what !== "clear" || m.deed(id, what).fits).map(what => what ? line(what) : null), { text: m.tr("Details"), act: () => root.showDetails() }];
    }

    function showDetails(): void {
        if (root.besides)
            root.paneWish = true;
        else
            root.paneOver = true;
    }

    function menuAt(item: var, x: real, y: real, list: var): void {
        if (!list.length)
            return;
        const at = item.mapToItem(root, x, y);
        menu.entries = list;
        menu.popup(at.x, at.y);
    }

    focus: true
    Component.onCompleted: table.forceActiveFocus()
    onLogOpenChanged: takeKeys()
    Keys.onPressed: event => {
        const m = root.model, ctrl = event.modifiers & Qt.ControlModifier;
        if (ctrl && event.key === Qt.Key_F || event.key === Qt.Key_F3)
            (root.logOpen ? logSearch : search).focusInput();
        else if (ctrl && (event.key === Qt.Key_1 || event.key === Qt.Key_2)) {
            m.closeLog();
            m.page = event.key === Qt.Key_1 ? "services" : "ports";
        } else if (ctrl && event.key === Qt.Key_L && root.service)
            m.openLog(root.service.id);
        else if (event.key === Qt.Key_Escape && root.navOver)
            root.navWish = 0;
        else if (event.key === Qt.Key_Escape && root.paneOver && !root.logOpen)
            root.paneOver = false;
        else if ((event.key === Qt.Key_Escape || event.key === Qt.Key_Left && event.modifiers & Qt.AltModifier) && root.logOpen)
            m.closeLog();
        else if (event.key === Qt.Key_Escape || event.key === Qt.Key_Down)
            root.takeKeys();
        else
            return;
        event.accepted = true;
    }

    Mica {
        anchors.fill: parent
        ui: root
    }

    // --- Title bar, 48 px ---
    Kit.TitleBar {
        id: titleBar

        width: parent.width
        height: 48
        ui: root
        win: root.win
        tr: text => root.model?.tr(text) ?? text
        close: () => root.win.askClose()

        Image {
            x: 16
            anchors.verticalCenter: parent.verticalCenter
            width: 16
            height: 16
            sourceSize: Qt.size(32, 32)
            mipmap: true
            source: Qt.resolvedUrl("icons/service.svg")
        }

        Kit.Words {
            visible: root.width >= 560
            x: 48
            anchors.verticalCenter: parent.verticalCenter
            ui: root
            text: root.model?.tr("Services") ?? ""
        }

        Field {
            id: search

            visible: !root.logOpen
            ui: root
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(378, parent.width - x - 154)
            x: Math.max(root.width >= 560 ? 120 : 44, Math.round((parent.width - 378) / 2))
            icon: "search"
            placeholder: root.ports ? root.model.tr("Search ports, programs and services") : root.model?.tr("Search services") ?? ""
            clearText: root.model?.tr("Clear the search") ?? ""
            onEdited: value => root.model.query = value
            onAccepted: root.takeKeys()

            // Typing would break a binding on the text
            Connections {
                target: root.model

                function onQueryChanged(): void {
                    if (search.text !== root.model.query)
                        search.text = root.model.query;
                }
            }
        }
    }

    // --- Content with one round corner ---
    Rectangle {
        id: sheet

        x: root.navOpen && !root.navOver ? 240 : 48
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

            PushButton {
                id: backButton

                visible: root.logOpen
                x: 8
                anchors.verticalCenter: parent.verticalCenter
                ui: root
                flat: true
                bare: true
                glyph: "back"
                text: root.model?.tr("Back to the services") ?? ""
                onClicked: root.model.closeLog()
            }

            Kit.Words {
                x: root.logOpen ? 52 : 16
                width: Math.max(0, (root.logOpen ? logTools.x : tools.x) - x - 8)
                anchors.verticalCenter: parent.verticalCenter
                ui: root
                size: 14
                strong: true
                text: root.logOpen ? root.model.tr("Log of %1").arg(root.model.serviceById[root.model.logId]?.name ?? root.model.logId) : root.ports ? root.model.tr("Open ports") : root.model?.kindNames[root.model.kind] ?? root.model?.tr("Services") ?? ""
            }

            Row {
                id: tools

                readonly property bool words: commands.width >= 680

                visible: !root.logOpen
                anchors.right: parent.right
                anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter

                component Command: PushButton {
                    ui: root
                    flat: true
                    bare: !tools.words
                }
                component Gap: Item {
                    width: 9
                    height: 32

                    Rectangle {
                        x: 4
                        width: 1
                        height: parent.height
                        color: root.line
                    }
                }

                Repeater {
                    model: root.ports ? ["web", "address", "end"] : ["start", "stop", "restart"]

                    Command {
                        required property string modelData
                        readonly property var deed: root.model?.deed(root.chosen, modelData) ?? null

                        enabled: deed !== null && !deed.off
                        glyph: ({ start: "play", stop: "stop", restart: "restart", web: "open", address: "copy", end: "prohibited" })[modelData]
                        text: deed?.text ?? ""
                        onClicked: deed.run()
                    }
                }
                Gap {}
                Command {
                    visible: !root.ports
                    enabled: root.service !== null
                    glyph: "log"
                    text: root.model?.tr("Log") ?? ""
                    onClicked: root.model.openLog(root.service.id)
                }
                Command {
                    bare: true
                    checked: root.besides ? root.paneWish : root.paneOver
                    enabled: root.chosen !== ""
                    glyph: "pane"
                    text: root.model?.tr("Details") ?? ""
                    onClicked: {
                        if (root.besides)
                            root.paneWish = !root.paneWish;
                        else
                            root.paneOver = !root.paneOver;
                    }
                }
                Command {
                    id: more

                    bare: true
                    enabled: root.chosen !== ""
                    glyph: "more"
                    text: root.model?.tr("More") ?? ""
                    onClicked: root.menuAt(more, more.width - 220, more.height + 4, root.entries())
                }
            }

            Row {
                id: logTools

                visible: root.logOpen
                anchors.right: parent.right
                anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                spacing: 4

                Field {
                    id: logSearch

                    width: Math.max(120, Math.min(260, commands.width - 440))
                    ui: root
                    icon: "search"
                    placeholder: root.model?.tr("Search the log") ?? ""
                    clearText: root.model?.tr("Clear the search") ?? ""
                    onEdited: value => root.model.logQuery = value
                    onAccepted: root.takeKeys()

                    Connections {
                        target: root.model

                        function onLogQueryChanged(): void {
                            if (logSearch.text !== root.model.logQuery)
                                logSearch.text = root.model.logQuery;
                        }
                    }
                }

                PushButton {
                    ui: root
                    flat: true
                    bare: commands.width < 620
                    checked: log.follow
                    glyph: "down"
                    text: root.model?.tr("Follow") ?? ""
                    hint: log.follow ? root.model?.tr("New lines scroll into view") ?? "" : root.model?.tr("Go to the newest line and stay there") ?? ""
                    onClicked: log.follow = !log.follow

                    Rectangle {
                        visible: log.follow
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottom: parent.bottom
                        width: 16
                        height: 3
                        radius: 1.5
                        color: root.accentColor
                    }
                }

                PushButton {
                    ui: root
                    flat: true
                    bare: commands.width < 620
                    enabled: (root.model?.shownLog.length ?? 0) > 0
                    glyph: "copy"
                    text: root.model?.tr("Copy") ?? ""
                    onClicked: root.model.copyLog()
                }
            }

            Rectangle {
                anchors.bottom: parent.bottom
                width: parent.width
                height: 1
                color: root.line
            }

            // Something is being done
            Item {
                visible: root.working
                y: parent.height - 2
                width: parent.width
                height: 3
                clip: true

                Rectangle {
                    id: runner

                    width: parent.width * 0.3
                    height: 3
                    radius: 1.5
                    color: root.accentColor

                    NumberAnimation on x {
                        running: root.working
                        loops: Animation.Infinite
                        from: -runner.width
                        to: commands.width
                        duration: 1400
                        easing.type: Easing.InOutQuad
                    }
                }
            }
        }

        Item {
            id: listPage

            visible: !root.logOpen
            anchors.top: commands.bottom
            anchors.bottom: parent.bottom
            width: parent.width - (pane.shown && root.besides ? pane.width : 0)

            Summary {
                id: summary

                x: 16
                y: 12
                width: parent.width - 32
                ui: root
            }

            Table {
                id: table

                readonly property int slack: width - 12     // the scroll bar
                readonly property var m: root.model

                y: summary.y + summary.height + 10
                width: parent.width
                height: parent.height - y
                ui: root
                sortBy: root.ports ? m?.portSort ?? "" : m?.sortBy ?? ""
                descending: m?.descending ?? false
                selected: root.chosen
                cell: root.cell
                nameOf: id => m.nameOf(id)
                Accessible.name: root.ports ? m.tr("Open ports") : m?.tr("Services") ?? ""
                columns: {
                    if (!m)
                        return [];
                    const w = slack;
                    if (root.ports) {
                        const list = [
                            { id: "port", title: m.tr("Port"), width: 72, sorts: true },
                            { id: "name", title: m.tr("Name"), width: 0, sorts: true },
                            { id: "protocol", title: m.tr("Protocol"), width: w >= 700 ? 68 : -1 },
                            { id: "address", title: m.tr("Address"), width: w >= 560 ? 130 : -1 },
                            { id: "program", title: m.tr("Program"), width: w >= 420 ? 130 : -1, sorts: true },
                            { id: "service", title: m.tr("Service"), width: w >= 860 ? 150 : -1 },
                            { id: "reach", title: m.tr("Who can reach it"), width: 152, sorts: true }
                        ].filter(c => c.width >= 0);
                        list[1].width = Math.max(90, w - list.reduce((n, c) => n + c.width, 0));
                        return list;
                    }
                    const list = [
                        { id: "name", title: m.tr("Name"), width: 0, sorts: true },
                        { id: "about", title: m.tr("Description"), width: w >= 720 ? 0 : -1 },
                        { id: "state", title: m.tr("Status"), width: 128, sorts: true },
                        { id: "boot", title: m.tr("Startup type"), width: w >= 560 ? 96 : -1, sorts: true },
                        { id: "scope", title: m.tr("Log on as"), width: w >= 900 ? 76 : -1 },
                        { id: "cpu", title: m.tr("CPU"), width: 60, right: true, sorts: true },
                        { id: "memory", title: m.tr("Memory"), width: w >= 380 ? 72 : -1, right: true, sorts: true }
                    ].filter(c => c.width >= 0);
                    const left = w - list.reduce((n, c) => n + c.width, 0);
                    const about = list.find(c => c.id === "about");
                    list[0].width = about ? Math.max(200, Math.min(300, Math.round(left * 0.44))) : Math.max(110, left);
                    if (about)
                        about.width = left - list[0].width;
                    return list;
                }
                rows: m ? [].concat(...m.groups.map(g => g.title ? [`#${g.title} (${g.ids.length})`, ...g.ids] : g.ids)) : []
                onSorted: column => m.sort(column)
                onPicked: id => m.choose(id)
                onUsed: id => root.showDetails()
                onMenuAsked: (id, item, x, y) => {
                    picked(id);
                    root.menuAt(item, x, y, root.entries());
                }
                onMoved: step => m.move(step)
            }

            // --- Nothing to show ---
            Column {
                visible: table.rows.length === 0
                anchors.horizontalCenter: table.horizontalCenter
                y: table.y + Math.max(60, (table.height - height) / 2)
                width: Math.min(420, parent.width - 48)
                spacing: 10

                Glyph {
                    anchors.horizontalCenter: parent.horizontalCenter
                    ui: root
                    size: 36
                    name: !root.model?.ready ? "services" : root.model.show === "failed" && !root.model.query && !root.ports ? "running" : root.model.query ? "search" : root.ports ? "ports" : "services"
                    color: name === "running" ? root.good : root.off
                }

                Kit.Words {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.Wrap
                    ui: root
                    size: 14
                    color: root.dim
                    text: root.model?.emptyText ?? ""
                }

                PushButton {
                    visible: Boolean(root.model?.ready && root.model.narrowed)
                    anchors.horizontalCenter: parent.horizontalCenter
                    ui: root
                    text: root.model?.tr("Show everything") ?? ""
                    onClicked: root.model.showEverything()
                }
            }
        }

        // --- Details: beside the list, or over it in a narrow window ---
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

        Details {
            id: pane

            readonly property bool shown: !root.logOpen && root.chosen !== "" && (root.besides ? root.paneWish : root.paneOver)

            visible: shown
            anchors.right: parent.right
            anchors.top: commands.bottom
            anchors.bottom: parent.bottom
            width: Math.min(324, sheet.width)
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

        Log {
            id: log

            visible: root.logOpen
            anchors.top: commands.bottom
            anchors.bottom: parent.bottom
            width: parent.width
            ui: root
            onMenuAsked: (line, item, x, y) => root.menuAt(item, x, y, [{ text: root.model.tr("Copy line"), act: () => root.model.copy(line.text) }, { text: root.model.tr("Copy all"), act: () => root.model.copyLog() }])
        }

        Notice {
            ui: root
        }
    }

    // --- Navigation: 48 px, or 240 with names; over the list in a narrow window ---
    MouseArea {
        anchors.fill: parent
        visible: root.navOver
        onClicked: root.navWish = 0
    }

    Rectangle {
        id: nav

        y: titleBar.height
        width: root.navOpen ? 240 : 48
        height: parent.height - y
        topRightRadius: root.navOver ? 8 : 0
        color: root.navOver ? root.menu : "transparent"
        border.width: root.navOver ? 1 : 0
        border.color: root.stroke
        clip: true

        component NavButton: Rectangle {
            id: button

            property string glyph: ""
            property string label: ""
            property int amount: -1
            property bool current: false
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
                visible: button.current
                anchors.verticalCenter: parent.verticalCenter
                width: 3
                height: navMouse.pressed ? 10 : 16
                radius: 1.5
                color: root.accentColor
            }

            Glyph {
                x: 12
                anchors.verticalCenter: parent.verticalCenter
                ui: root
                name: button.glyph
            }

            Kit.Words {
                visible: root.navOpen
                x: 44
                width: parent.width - x - 44
                anchors.verticalCenter: parent.verticalCenter
                ui: root
                size: 14
                text: button.label
            }

            Kit.Words {
                visible: root.navOpen && button.amount >= 0
                anchors.right: parent.right
                anchors.rightMargin: 12
                anchors.verticalCenter: parent.verticalCenter
                ui: root
                color: root.dim
                text: button.amount
            }

            MouseArea {
                id: navMouse

                anchors.fill: parent
                hoverEnabled: true
                onClicked: button.clicked()
            }

            Kit.Hint {
                ui: root
                text: button.label
                shown: navMouse.containsMouse && !root.navOpen
                side: true
            }
        }

        function go(page: string, kind: string): void {
            root.model.visit(page, kind);
            root.paneOver = false;
            if (root.navOver)
                root.navWish = 0;
        }

        Flickable {
            anchors.fill: parent
            contentHeight: places.height + 8
            boundsBehavior: Flickable.StopAtBounds
            interactive: contentHeight > height

            Column {
                id: places

                y: 4
                width: parent.width
                spacing: 4

                NavButton {
                    width: 40
                    glyph: "menu"
                    label: root.navOpen ? root.model?.tr("Close navigation") ?? "" : root.model?.tr("Open navigation") ?? ""
                    onClicked: root.navWish = root.navOpen ? 0 : 1
                }

                NavButton {
                    glyph: "services"
                    label: root.model?.tr("Services") ?? ""
                    amount: root.model?.services.length ?? 0
                    current: !root.ports && root.model?.kind === ""
                    onClicked: nav.go("services", "")
                }

                NavButton {
                    glyph: "ports"
                    label: root.model?.tr("Open ports") ?? ""
                    amount: root.model?.ports.length ?? 0
                    current: root.ports
                    onClicked: nav.go("ports", "")
                }

                Item {
                    width: parent.width
                    height: 9

                    Rectangle {
                        x: 12
                        y: 4
                        width: parent.width - 24
                        height: 1
                        color: root.dark ? "#1affffff" : "#14000000"
                    }
                }

                Repeater {
                    model: ScriptModel {
                        values: (root.model?.kinds ?? []).map(k => k.id)
                    }

                    NavButton {
                        required property string modelData

                        glyph: modelData
                        label: root.model.kindNames[modelData]
                        amount: root.model.kinds.find(k => k.id === modelData)?.count ?? 0
                        current: !root.ports && root.model.kind === modelData
                        onClicked: nav.go("services", modelData)
                    }
                }
            }
        }
    }

    Flyout {
        id: menu

        parent: root
        ui: root
        onClosed: root.takeKeys()
    }

    Kit.Question {
        id: question

        readonly property var asking: root.model?.asking ?? null

        ui: root
        Accessible.role: Accessible.Dialog
        Accessible.name: asking ? `${asking.title} ${asking.body}` : ""
        onAskingChanged: {
            if (!asking) {
                question.asked = null;
                root.takeKeys();
                return;
            }
            question.ask({
                title: asking.title,
                body: asking.body,
                answers: [[asking.accept, () => root.model.answer(true)], [root.model.tr("Cancel"), () => root.model.answer(false)]]
            });
        }
    }
}
