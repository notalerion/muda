// SPDX-License-Identifier: GPL-3.0-or-later
// Services for the windows style: what services.msc would be next to Task Manager and Settings of
// Windows 11 24H2. Title bar 48 px with the search, rail 48 or 240 px, command bar 48 px, rows 28 px.
// model: ../Services.qml. look: ../Look.qml.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "../kit" as Kit

FocusScope {
    id: root

    required property var model
    required property var look
    readonly property var win: look.win
    readonly property bool dark: look.dark
    readonly property color accentColor: look.accentColor
    readonly property color accentInk: look.accentInk
    readonly property color base: look.base
    readonly property color content: look.sheet
    readonly property color strip: look.content
    readonly property color card: look.card
    readonly property color cardStroke: dark ? "#1affffff" : "#0f000000"
    readonly property color line: Qt.alpha(look.text, 0.1)
    readonly property color text: look.text
    readonly property color dim: look.dim
    readonly property color off: look.off
    readonly property color hover: look.hover
    readonly property color pressed: look.pressed
    readonly property color selection: Qt.tint(look.content, Qt.alpha(look.accentColor, 0.14))
    readonly property color menu: look.menu
    readonly property color stroke: look.stroke
    readonly property color strokeStrong: dark ? "#9a9a9a" : "#868686"
    readonly property color control: look.control
    readonly property color controlHover: Qt.tint(look.control, Qt.alpha(look.text, 0.03))
    readonly property color controlStroke: look.cardLine
    // System colours of WinUI: critical, caution, success
    readonly property color bad: look.bad
    readonly property color badBack: dark ? "#442726" : "#fde7e9"
    readonly property color warn: dark ? "#fce100" : "#9d5d00"
    readonly property color warnBack: dark ? "#433519" : "#fff4ce"
    readonly property color good: look.good
    readonly property string font: look.font
    readonly property string iconFont: segoe.status === FontLoader.Ready ? segoe.name : ""
    // Heat behind the numbers, as in Task Manager
    readonly property var heat: (dark ? [0.16, 0.34, 0.5, 0.66, 0.82] : [0.09, 0.22, 0.36, 0.5, 0.66]).map(a => {
        const c = Qt.color(root.dark ? "#0078d4" : "#4a5fc0"), b = root.content;
        return Qt.rgba(b.r + (c.r - b.r) * a, b.g + (c.g - b.g) * a, b.b + (c.b - b.b) * a, 1);
    })

    // Hyprland calls every window maximized; the size tells the truth
    readonly property bool filled: win?.screen ? width >= win.screen.width - 24 : false
    readonly property bool roomy: width >= 1080
    property int navWish: -1               // what the menu button said: 1 open, 0 closed
    readonly property bool navOpen: navWish < 0 ? roomy : navWish === 1
    readonly property bool navOver: navOpen && width < 900
    property bool paneWish: true           // beside the list
    property bool paneOver: false          // over the list, when there is no room beside it
    readonly property bool besides: sheet.width >= 860
    readonly property bool logOpen: (model?.logId ?? "") !== ""
    readonly property bool ports: model?.page === "ports"
    // What the buttons work on: never something the list does not show
    readonly property var service: !ports && model.shown.includes(model.selected) ? model.current : null
    readonly property var port: ports && model.shownPorts.includes(model.selectedPort) ? model.currentPort : null
    readonly property string chosen: service?.id ?? port?.id ?? ""
    readonly property bool working: Object.values(model?.busy ?? {}).some(w => w !== "pin")

    FontLoader {
        id: segoe

        source: Quickshell.env("MUDA_ICON_FONT") ? `file://${Quickshell.env("MUDA_ICON_FONT")}` : ""
    }

    function runs(s: var): bool {
        return s.state !== "stopped" && s.state !== "failed";
    }

    function pictureOf(s: var, large: bool): string {
        const own = s.icon ? (s.icon.startsWith("/") ? `file://${s.icon}` : Quickshell.iconPath(s.icon, true)) : "";
        return own || Qt.resolvedUrl(large ? "icons/service-large.svg" : "icons/service.svg");
    }

    function fill(): void {
        Quickshell.execDetached(["hyprctl", "eval", "hl.dispatch(hl.dsp.window.fullscreen({ mode = 'maximized' }))"]);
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
            cpu: () => ({ text: root.runs(s) ? model.percent(s.cpu) : "", heat: s.cpu >= 50 ? 4 : s.cpu >= 20 ? 3 : s.cpu >= 5 ? 2 : s.cpu >= 0.5 ? 1 : 0 }),
            memory: () => ({ text: model.size(s.memory), heat: s.memory >= 4e9 ? 4 : s.memory >= 1.5e9 ? 3 : s.memory >= 5e8 ? 2 : s.memory >= 1e8 ? 1 : 0 }),
            scope: () => ({ text: s.scope === "user" ? model.tr("You") : model.tr("System") })
        };
        const f = texts[column];
        return f ? f() : {};
    }

    function entries(): var {
        const m = root.model;
        if (root.ports) {
            const p = root.port;
            return p ? [
                { text: m.tr("Open in browser"), off: !p.web, act: () => m.openWeb(p.id) },
                { text: m.tr("Copy address"), act: () => m.copyAddress(p.id) },
                null,
                { text: m.tr("Go to service"), off: !m.serviceById[p.service], act: () => m.goToService(p.service) },
                { text: m.tr("End program"), off: !p.mine, act: () => m.end(p.id) },
                null,
                { text: m.tr("Details"), act: () => root.showDetails() }
            ] : [];
        }
        const s = root.service;
        if (!s)
            return [];
        const on = root.runs(s), busy = Boolean(m.busy[s.id]);
        return [
            { text: m.tr("Start"), off: on || busy, act: () => m.act(s.id, "start") },
            { text: m.tr("Stop"), off: !on || busy, act: () => m.act(s.id, "stop") },
            { text: m.tr("Restart"), off: !on || busy, act: () => m.act(s.id, "restart") },
            null,
            { text: m.tr("Start by itself"), checked: s.boot === "on", off: s.boot === "fixed" || busy, act: () => m.act(s.id, s.boot === "on" ? "disable" : "enable") },
            { text: m.tr("Favorite"), checked: s.pinned, act: () => m.pin(s.id, !s.pinned) },
            null,
            { text: m.tr("Open log"), act: () => m.openLog(s.id) },
            { text: m.tr("Open file location"), off: !s.file, act: () => m.openFolder(s.id) },
            { text: m.tr("Copy service name"), act: () => m.copy(s.unit) },
            ...(s.state === "failed" ? [{ text: m.tr("Clear the failure"), off: busy, act: () => m.act(s.id, "clear") }] : []),
            null,
            { text: m.tr("Details"), act: () => root.showDetails() }
        ];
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
    Item {
        id: titleBar

        width: parent.width
        height: 48

        MouseArea {
            anchors.fill: parent
            onDoubleClicked: root.fill()

            DragHandler {
                target: null
                dragThreshold: 4
                onActiveChanged: {
                    if (active)
                        root.win.startSystemMove();
                }
            }
        }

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

        Row {
            anchors.right: parent.right

            Repeater {
                model: ["minimize", "maximize", "close"]

                Rectangle {
                    id: caption

                    required property string modelData
                    readonly property bool closes: modelData === "close"

                    function use(): void {
                        if (closes)
                            root.win.askClose();
                        else if (modelData === "maximize")
                            root.fill();
                        else // Hyprland itself has no minimize; ours keeps the window in the taskbar
                            Quickshell.execDetached(["hyprctl", "eval", "require('hyprland.minimize').minimize()"]);
                    }

                    width: 46
                    height: 32
                    color: captionMouse.containsMouse ? (closes ? (captionMouse.pressed ? "#b62d1f" : "#c42b1c") : captionMouse.pressed ? root.pressed : root.hover) : "transparent"
                    Accessible.role: Accessible.Button
                    Accessible.name: closes ? root.model.tr("Close") : modelData === "minimize" ? root.model.tr("Minimize") : root.filled ? root.model.tr("Restore") : root.model.tr("Maximize")
                    Accessible.onPressAction: use()

                    Glyph {
                        anchors.centerIn: parent
                        ui: root
                        size: 10
                        name: `caption-${caption.modelData === "maximize" && root.filled ? "restore" : caption.modelData}`
                        color: caption.closes && captionMouse.containsMouse ? "#ffffff" : root.text
                    }

                    MouseArea {
                        id: captionMouse

                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: caption.use()
                    }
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
                readonly property var s: root.service
                readonly property var p: root.port
                readonly property bool free: s !== null && !root.model.busy[s.id]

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

                Command {
                    visible: !root.ports
                    enabled: tools.free && !root.runs(tools.s)
                    glyph: "play"
                    text: root.model?.tr("Start") ?? ""
                    onClicked: root.model.act(tools.s.id, "start")
                }
                Command {
                    visible: !root.ports
                    enabled: tools.free && root.runs(tools.s)
                    glyph: "stop"
                    text: root.model?.tr("Stop") ?? ""
                    onClicked: root.model.act(tools.s.id, "stop")
                }
                Command {
                    visible: !root.ports
                    enabled: tools.free && root.runs(tools.s)
                    glyph: "restart"
                    text: root.model?.tr("Restart") ?? ""
                    onClicked: root.model.act(tools.s.id, "restart")
                }
                Command {
                    visible: root.ports
                    enabled: tools.p?.web ?? false
                    glyph: "open"
                    text: root.model?.tr("Open in browser") ?? ""
                    onClicked: root.model.openWeb(tools.p.id)
                }
                Command {
                    visible: root.ports
                    enabled: tools.p !== null
                    glyph: "copy"
                    text: root.model?.tr("Copy address") ?? ""
                    onClicked: root.model.copyAddress(tools.p.id)
                }
                Command {
                    visible: root.ports
                    enabled: (tools.p?.mine ?? false) && !root.model.busy[tools.p.id]
                    glyph: "prohibited"
                    text: root.model?.tr("End program") ?? ""
                    onClicked: root.model.end(tools.p.id)
                }
                Gap {}
                Command {
                    visible: !root.ports
                    enabled: tools.s !== null
                    glyph: "log"
                    text: root.model?.tr("Log") ?? ""
                    onClicked: root.model.openLog(tools.s.id)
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
                nameOf: id => {
                    const s = m.serviceById[id], p = m.portById[id];
                    return root.ports ? p ? `${p.port} ${p.name}, ${m.reachText(p)}` : "" : s ? `${s.name}, ${m.stateText(s)}` : "";
                }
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
                // Heads only when there is more than one group of rows
                rows: {
                    if (!m)
                        return [];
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
                    const part = (title, list) => list.length ? [`#${title} (${list.length})`, ...list] : [];
                    return [...part(m.tr("Needs attention"), bad), ...part(m.tr("Favorites"), pinned), ...part(m.tr("Services"), rest)];
                }
                onSorted: column => m.sort(column)
                onPicked: id => {
                    if (root.ports)
                        m.selectedPort = id;
                    else
                        m.selected = id;
                }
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
                    text: {
                        const m = root.model;
                        if (!m?.ready)
                            return m?.tr("Reading the services...") ?? "";
                        if (m.query)
                            return m.tr("Nothing here is called \"%1\".").arg(m.query);
                        if (root.ports)
                            return m.reach === "outside" ? m.tr("No port can be reached from outside.") : m.tr("No program listens on a port.");
                        return m.show === "failed" ? m.tr("Everything is fine. No service has failed.") : m.tr("There are no services to show.");
                    }
                }

                PushButton {
                    visible: root.model?.ready && (root.model.query !== "" || root.model.kind !== "" || root.model.show !== "all" || root.model.reach !== "")
                    anchors.horizontalCenter: parent.horizontalCenter
                    ui: root
                    text: root.model?.tr("Show everything") ?? ""
                    onClicked: {
                        root.model.query = root.model.kind = root.model.reach = "";
                        root.model.show = "all";
                    }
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

        // --- What went wrong, and "copied" ---
        Rectangle {
            id: notice

            property string copied: ""
            readonly property string message: root.model?.error || copied
            readonly property bool wrong: (root.model?.error ?? "") !== ""

            visible: message !== ""
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 16
            width: Math.min(noticeWords.implicitWidth + 96, parent.width - 32)
            height: noticeWords.height + 28
            radius: 8
            color: wrong ? root.badBack : root.menu
            border.color: root.stroke
            Accessible.role: Accessible.AlertMessage
            Accessible.name: message

            Connections {
                target: root.model

                function onCopied(what: string): void {
                    notice.copied = root.model.tr("Copied");
                    gone.restart();
                }

                function onErrorChanged(): void {
                    if (root.model.error)
                        notice.copied = "";
                }
            }

            Timer {
                id: gone

                interval: 1800
                onTriggered: notice.copied = ""
            }

            Glyph {
                x: 16
                y: 14
                ui: root
                name: notice.wrong ? "failed" : "check"
                color: notice.wrong ? root.bad : root.text
            }

            Kit.Words {
                id: noticeWords

                x: 44
                y: 14
                width: parent.width - 92
                ui: root
                size: 14
                wrapMode: Text.Wrap
                maximumLineCount: 4
                text: notice.message
            }

            PushButton {
                visible: notice.wrong
                anchors.right: parent.right
                anchors.rightMargin: 6
                y: 7
                ui: root
                flat: true
                bare: true
                glyph: "dismiss"
                glyphSize: 12
                text: root.model?.tr("Close") ?? ""
                onClicked: root.model.error = ""
            }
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
            const m = root.model;
            m.closeLog();
            m.page = page;
            m.kind = kind;
            m.show = "all";
            m.reach = "";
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
