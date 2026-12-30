// SPDX-License-Identifier: GPL-3.0-or-later
// Nothing/Glyph status bar: visual design adapted from glyph-rice bar/Bar.qml (GPL-3.0),
// rewritten for muda slot tokens, services, bus, responsive geometry, and zero idle wakeups.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import "../../../styles/nothing"
import "../menu.js" as Menu

// qmllint disable uncreatable-type
PanelWindow {
    // qmllint enable uncreatable-type
    id: root

    required property var tokens
    required property var services
    required property var bus
    property bool committed: false

    readonly property bool surfaceReady: true
    readonly property bool mustMap: true
    readonly property string surfaceNamespace: WlrLayershell.namespace

    readonly property bool vertical: (root.tokens?.position ?? "top") === "left"
    // The options of the taskbar that fit this bar: look, shape, height, screens, clock
    readonly property var options: root.services?.taskbar ?? null
    readonly property bool floating: (root.options?.get("shape") ?? "full") !== "full"
    readonly property int thickness: ({ small: 24, large: 36 })[root.options?.get("height")] ?? Math.max(24, Number(root.tokens?.thickness ?? 28))
    readonly property int outerMargin: root.floating ? root.options.get("margin") : Math.max(0, Number(root.tokens?.margin ?? 0))
    readonly property int pillRadius: root.floating ? Math.min(root.thickness / 2, root.options.get("radius")) : Math.max(0, Number(root.tokens?.radius ?? 0))
    readonly property bool shown: !(root.options?.get("hiddenScreens") ?? []).includes(root.screenNameKey)
    readonly property var look: root.options?.lookFor(root.screenNameKey, root.launcherOpen ? "launcher" : root.taskViewOpen ? "taskView" : "", root.powerProfile === "power-saver") ?? null
    readonly property bool plainLook: !root.look || root.look.look === "normal" || root.look.look === "acrylic"
    readonly property bool styleDark: String(root.tokens?.mode ?? "dark") !== "light"
    readonly property bool dark: root.options?.darkOn(root.screenNameKey, root.look, root.styleDark) ?? root.styleDark
    property bool taskViewOpen: false
    readonly property int reservedSize: root.shown ? root.thickness + root.outerMargin * 2 : 1
    readonly property int reportedExclusiveZone: root.committed && root.shown ? root.reservedSize : 0

    readonly property string screenNameKey: root.screen ? root.screen.name : ""

    property bool launcherOpen: false
    property bool powerOpen: false
    property bool quickOpen: false
    property bool notificationsOpen: false

    readonly property bool markLive: root.launcherOpen
        || Boolean(root.services?.system?.idleInhibit)
        || Boolean(root.services?.system?.gameMode)

    readonly property int activeWorkspaceId: {
        const wm = root.services?.wm;
        if (!wm)
            return 1;
        if (typeof wm.activeWorkspaceFor === "function")
            return Number(wm.activeWorkspaceFor(root.screenNameKey)) || Number(wm.activeWorkspaceId) || 1;
        return Number(wm.activeWorkspaceId) || 1;
    }

    readonly property var workspaceIds: {
        const raw = root.services?.wm?.desktopsFor?.(root.screenNameKey).map(d => d.id) ?? root.services?.wm?.workspaces;
        const ids = [];
        if (raw && typeof raw.length === "number") {
            for (let i = 0; i < raw.length && ids.length < 10; i++) {
                const n = Number(raw[i]);
                if (Number.isFinite(n) && n > 0 && !ids.includes(n))
                    ids.push(n);
            }
        }
        if (ids.length === 0)
            return [1];
        return ids;
    }

    readonly property string activeWindowTitle: {
        const list = root.services?.wm?.toplevels;
        if (!list || typeof list.length !== "number" || list.length === 0)
            return "";
        let chosen = null;
        for (let i = 0; i < list.length; i++) {
            const item = list[i];
            if (!item || item.isMinimized)
                continue;
            if (item.activated && (!item.monitor || item.monitor === root.screenNameKey)) {
                chosen = item;
                break;
            }
            if (!chosen && Number(item.workspaceId) === root.activeWorkspaceId)
                chosen = item;
        }
        if (!chosen)
            return "";
        const rawTitle = String(chosen.title ?? "").trim();
        const rawApp = String(chosen.appId ?? "").trim();
        // The name people know, else what the window calls itself
        const known = String((rawApp !== "" ? root.services?.apps?.identity?.(rawApp)?.name : "") ?? "");
        const shortApp = known !== "" && known !== rawApp ? known : rawApp.includes(".") ? rawApp.split(".").pop() : rawApp;
        if (shortApp !== "" && rawTitle !== "" && rawTitle.toLowerCase() !== shortApp.toLowerCase())
            return `${shortApp} · ${rawTitle}`;
        return rawTitle !== "" ? rawTitle : shortApp;
    }

    readonly property string shortDateText: {
        const d = root.services?.clock?.date ?? new Date();
        const locName = String(root.services?.i18n?.locale || "en_US");
        return Qt.locale(locName).toString(d, root.vertical ? "ddd" : "ddd d");
    }

    readonly property bool hasBattery: Boolean(root.services?.power?.hasBattery)
    readonly property int batteryPercent: Math.max(0, Math.min(100, Math.round(Number(root.services?.power?.batteryPercent ?? 100))))
    readonly property bool batteryCharging: Boolean(root.services?.power?.charging)
    readonly property bool batteryLow: !root.batteryCharging && root.batteryPercent < 15
    // Backup power: { on, shortText, togglePanel }, null without a battery
    readonly property var reserve: root.services?.power?.reserve ?? null
    readonly property bool backup: Boolean(root.reserve?.on)

    function openBattery(): void {
        if (root.backup)
            root.reserve.togglePanel(root.screenNameKey, root.vertical ? "left" : "top");
        else
            root.bus.toggle("quickSettings", root.screenNameKey);
    }
    readonly property string powerProfile: String(root.services?.power?.profile ?? "balanced")
    readonly property int powerProfileRank: root.powerProfile === "performance"
        ? 2
        : (root.powerProfile === "power-saver" ? 0 : 1)

    readonly property bool netConnected: Boolean(root.services?.network?.connected)
    readonly property bool wifiEnabled: root.services?.network?.wifiEnabled !== false
    // Another dot picture than the fan: cable, no internet, nothing, flight mode; "" means Wi-Fi
    readonly property string netGlyph: {
        const net = root.services?.network;
        if (net?.airplane && !root.netConnected)
            return "airplane";
        if (!root.netConnected)
            return root.wifiEnabled && !net?.wifiProblem ? "" : "network_off";
        if (net.online === false)
            return "network_limited";
        return net.type === "ethernet" ? "ethernet" : "";
    }
    readonly property int netStrength: Math.max(0, Math.min(100, Number(root.services?.network?.strength ?? (root.netConnected ? 100 : 0))))

    readonly property bool btAvailable: Boolean(root.services?.bluetooth?.available)
    readonly property bool btEnabled: Boolean(root.services?.bluetooth?.enabled)
    readonly property int btConnectedCount: Math.max(0, Number(root.services?.bluetooth?.connectedCount ?? 0))

    readonly property bool audioMuted: Boolean(root.services?.audio?.muted)
    readonly property real audioVolume: Math.max(0, Math.min(1, Number(root.services?.audio?.volume ?? 0.5)))

    readonly property bool dndEnabled: Boolean(root.services?.notifications?.dnd)
    readonly property int unreadCount: Math.max(0, Number(root.services?.notifications?.count ?? 0))

    function syncBusOpenState(): void {
        if (!root.bus || typeof root.bus.isOpen !== "function")
            return;
        root.launcherOpen = Boolean(root.bus.isOpen("launcher", root.screenNameKey));
        root.powerOpen = Boolean(root.bus.isOpen("power", root.screenNameKey));
        root.quickOpen = Boolean(root.bus.isOpen("quickSettings", root.screenNameKey));
        root.notificationsOpen = Boolean(root.bus.isOpen("notifications", root.screenNameKey));
    }

    property var occupiedWorkspaces: ({})
    property string occupiedSignature: ""

    readonly property var toplevelList: root.services?.wm?.toplevels ?? []

    function syncOccupied(): void {
        const list = root.toplevelList;
        const occ = ({});
        const ids = [];
        if (list && typeof list.length === "number") {
            for (let i = 0; i < list.length; i++) {
                const ws = Number(list[i]?.workspaceId);
                if (ws > 0 && !occ[ws]) {
                    occ[ws] = true;
                    ids.push(ws);
                }
            }
        }
        ids.sort((a, b) => a - b);
        const sig = ids.join(",");
        if (sig !== root.occupiedSignature) {
            root.occupiedSignature = sig;
            root.occupiedWorkspaces = occ;
        }
    }

    onToplevelListChanged: root.syncOccupied()

    function isWorkspaceOccupied(wsId: int): bool {
        return Boolean(root.occupiedWorkspaces[wsId]);
    }

    function stepWorkspace(delta: int): void {
        const ids = root.workspaceIds;
        if (!ids || ids.length === 0 || delta === 0)
            return;
        const idx = ids.indexOf(root.activeWorkspaceId);
        const cur = idx >= 0 ? idx : 0;
        const offset = delta % ids.length;
        const nextIdx = (cur + offset + ids.length) % ids.length;
        if (root.services?.wm && typeof root.services.wm.focusWorkspace === "function")
            root.services.wm.focusWorkspace(ids[nextIdx], root.screenNameKey);
    }

    function accumulateWheelSteps(currentAccum: int, delta: int): var {
        if (delta === 0)
            return { accum: currentAccum, steps: 0 };
        let nextAccum = (currentAccum !== 0 && Math.sign(delta) !== Math.sign(currentAccum))
            ? 0
            : currentAccum;
        nextAccum += delta;
        const steps = Math.trunc(nextAccum / 120);
        if (steps !== 0)
            nextAccum -= steps * 120;
        return { accum: nextAccum, steps: steps };
    }

    function stepVolume(delta: real): void {
        if (root.services?.audio && typeof root.services.audio.setVolume === "function")
            root.services.audio.setVolume(root.audioVolume + delta);
    }

    function cyclePowerProfile(): void {
        const modes = ["power-saver", "balanced", "performance"];
        const next = modes[(root.powerProfileRank + 1) % modes.length];
        if (root.services?.power && typeof root.services.power.setProfile === "function")
            root.services.power.setProfile(next);
    }

    // The part of slots/bar/menu.js under the pointer: named by objectName "menu:PART"
    function partAt(x: real, y: real): string {
        let item = barBody;
        let at = root.vertical ? Qt.point(barBody.width / 2, y) : Qt.point(x, barBody.height / 2);
        let part = "bar";
        for (let next = item.childAt(at.x, at.y); next; next = item.childAt(at.x, at.y)) {
            at = item.mapToItem(next, at.x, at.y);
            item = next;
            if (item.objectName.startsWith("menu:"))
                part = item.objectName.slice(5);
        }
        return part;
    }

    readonly property bool seconds: Boolean(root.options?.get("seconds"))

    // Wakes up every second only when asked for
    SystemClock {
        id: secondClock

        enabled: root.seconds && root.shown && root.committed && !Boolean(root.services?.session?.locked)
        precision: SystemClock.Seconds
    }

    visible: root.committed
    color: "transparent"
    implicitHeight: root.reservedSize
    implicitWidth: root.reservedSize

    anchors {
        top: true
        left: true
        right: !root.vertical
        bottom: root.vertical
    }

    WlrLayershell.namespace: "muda-proto-bar-nothing"
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.exclusionMode: ExclusionMode.Normal
    WlrLayershell.exclusiveZone: root.reportedExclusiveZone

    Component.onCompleted: {
        root.syncBusOpenState();
        root.syncOccupied();
    }

    GlyphPalette {
        id: pal

        // Clear over a light wallpaper: the colours of the light style, and the other way round
        tokens: root.dark === root.styleDark ? root.tokens : Object.assign({}, root.tokens, { mode: root.dark ? "dark" : "light" })
    }

    Connections {
        target: root.bus

        function onSlotOpenChanged(slot: string, screenName: string, isOpen: bool): void {
            if (screenName !== "" && screenName !== root.screenNameKey)
                return;
            if (slot === "taskView")
                root.taskViewOpen = isOpen;
            else if (slot === "launcher")
                root.launcherOpen = isOpen;
            else if (slot === "power")
                root.powerOpen = isOpen;
            else if (slot === "quickSettings")
                root.quickOpen = isOpen;
            else if (slot === "notifications")
                root.notificationsOpen = isOpen;
        }
    }

    Rectangle {
        id: barBody

        readonly property int span: root.thickness
        readonly property int edgePad: Math.max(10, Math.round(span * 0.42))
        readonly property int markBox: Math.max(16, Math.min(34, span - 10))
        readonly property int dotThick: span >= 40 ? 7 : 5
        readonly property int activePillLen: span >= 40 ? 24 : 16
        readonly property int clockPx: Math.max(15, Math.min(30, Math.round(span * 0.60)))
        readonly property int metaPx: span >= 40 ? 10 : 9

        x: root.outerMargin
        y: root.outerMargin
        width: Math.max(0, parent.width - root.outerMargin * 2)
        height: Math.max(0, parent.height - root.outerMargin * 2)
        radius: root.pillRadius
        visible: root.shown
        color: {
            if (root.plainLook)
                return root.pillRadius > 0 || root.outerMargin > 0 ? pal.s1 : pal.bg;
            const c = Qt.color(root.look.color);
            return Qt.rgba(c.r, c.g, c.b, root.look.look === "clear" ? 0 : root.look.look === "opaque" ? 1 : root.look.strength);
        }
        border {
            width: (root.pillRadius > 0 || root.outerMargin > 0) && root.options?.get("line") !== false ? 1 : 0
            color: pal.s3
        }

        // Docked hairline separator when radius and margin are 0
        Rectangle {
            visible: root.pillRadius === 0 && root.outerMargin === 0 && root.options?.get("line") !== false
            x: root.vertical ? parent.width - 1 : 0
            y: root.vertical ? 0 : parent.height - 1
            width: root.vertical ? 1 : parent.width
            height: root.vertical ? parent.height : 1
            color: pal.s3
        }

        WheelHandler {
            id: barWheel

            property int scrollAccum: 0

            enabled: !hAudioHover.hovered && !vQuickHover.hovered
            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
            onWheel: event => {
                const raw = event.angleDelta.y !== 0 ? event.angleDelta.y : event.angleDelta.x;
                const res = root.accumulateWheelSteps(barWheel.scrollAccum, raw);
                barWheel.scrollAccum = res.accum;
                if (res.steps !== 0)
                    root.stepWorkspace(-res.steps);
            }
        }

        // The pictures only take the left button: a right click anywhere on the bar comes here
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.RightButton
            onClicked: event => barMenu.open(barBody, root.vertical ? barBody.width + 6 : event.x, root.vertical ? event.y : barBody.height + 6,
                Menu.items(root.partAt(event.x, event.y), root.services, root.screenNameKey, {
                    taskView: () => root.bus.toggle("taskView", root.screenNameKey)
                }))
        }

        GlyphMenu {
            id: barMenu

            pal: pal
            side: root.vertical ? "left" : "top"
        }

        // 1. Launcher mark: 16-dot ring with single center dot (Nothing Red when live or launcher open).
        Item {
            id: launcherMark

            x: root.vertical ? Math.round((barBody.width - width) / 2) : barBody.edgePad
            y: root.vertical ? barBody.edgePad : Math.round((barBody.height - height) / 2)
            width: barBody.markBox
            height: barBody.markBox

            GlyphRing {
                anchors.fill: parent
                count: 16
                dotSize: barBody.markBox >= 26 ? 3 : 2
                value: 1.0
                onColor: markMouse.containsMouse ? pal.fg : pal.fade(pal.fg, 0.9)
                offColor: pal.s3
                animated: false
            }

            Rectangle {
                readonly property int centerDot: Math.max(4, Math.round(barBody.markBox * 0.26))

                anchors.centerIn: parent
                width: centerDot
                height: centerDot
                radius: centerDot / 2
                color: root.markLive ? pal.accent : pal.fg

                Behavior on color {
                    enabled: root.visible

                    ColorAnimation {
                        duration: pal.glideMs
                    }
                }
            }

            MouseArea {
                id: markMouse

                anchors {
                    fill: parent
                    margins: -4
                }
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onContainsMouseChanged: root.bus.emit("slot.soon", root.screenNameKey, { slot: "launcher", soon: containsMouse })
                onClicked: root.bus.toggle("launcher", root.screenNameKey)
            }
        }

        // Widgets: four small cards. Only where the slot has them
        Item {
            id: widgetsMark

            readonly property int side: Math.max(4, Math.round(barBody.markBox * 0.24))
            readonly property int space: Math.max(10, Math.round(barBody.span * 0.4))

            visible: Boolean(root.services.widgets?.engine)
            x: root.vertical ? Math.round((barBody.width - width) / 2) : launcherMark.x + launcherMark.width + space
            y: root.vertical ? launcherMark.y + launcherMark.height + space : Math.round((barBody.height - height) / 2)
            width: side * 2 + 2
            height: width

            Grid {
                columns: 2
                spacing: 2

                Repeater {
                    model: 4

                    delegate: Rectangle {
                        required property int index

                        width: widgetsMark.side
                        height: width
                        radius: 1
                        color: index === 1 && widgetsMouse.containsMouse ? pal.accent : widgetsMouse.containsMouse ? pal.fg : pal.fade(pal.fg, 0.7)
                    }
                }
            }

            MouseArea {
                id: widgetsMouse

                anchors {
                    fill: parent
                    margins: -5
                }
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onContainsMouseChanged: root.bus.emit("slot.soon", root.screenNameKey, { slot: "widgets", soon: containsMouse })
                onClicked: root.bus.toggle("widgets", root.screenNameKey)
            }
        }

        // 2. Workspace track: active stretches into a white pill, occupied grey, empty s3.
        Item {
            id: workspaceTrack

            readonly property Item before: widgetsMark.visible ? widgetsMark : launcherMark
            readonly property int gap: Math.max(6, Math.round(barBody.span * 0.22))

            x: root.vertical
                ? Math.round((barBody.width - width) / 2)
                : (before.x + before.width + Math.max(14, Math.round(barBody.span * 0.55)))
            y: root.vertical
                ? (before.y + before.height + Math.max(14, Math.round(barBody.span * 0.55)))
                : Math.round((barBody.height - height) / 2)
            width: root.vertical ? wsColumn.implicitWidth : wsRow.implicitWidth
            height: root.vertical ? wsColumn.implicitHeight : wsRow.implicitHeight

            Row {
                id: wsRow

                visible: !root.vertical
                spacing: workspaceTrack.gap

                Repeater {
                    model: root.vertical ? 0 : root.workspaceIds.length

                    Rectangle {
                        id: hWsPill

                        required property int index

                        readonly property int wsId: Number(root.workspaceIds[hWsPill.index] ?? (hWsPill.index + 1))
                        readonly property bool active: hWsPill.wsId === root.activeWorkspaceId
                        readonly property bool occupied: !hWsPill.active && root.isWorkspaceOccupied(hWsPill.wsId)
                        property real pillLen: hWsPill.active ? barBody.activePillLen : barBody.dotThick

                        width: hWsPill.pillLen
                        height: barBody.dotThick
                        radius: barBody.dotThick / 2
                        color: hWsPill.active ? pal.fg : (hWsPill.occupied ? pal.grey : pal.s3)

                        Behavior on pillLen {
                            enabled: root.visible

                            NumberAnimation {
                                duration: pal.glideMs
                                easing.type: Easing.OutQuart
                            }
                        }

                        Behavior on color {
                            enabled: root.visible

                            ColorAnimation {
                                duration: pal.glideMs
                            }
                        }

                        MouseArea {
                            anchors {
                                fill: parent
                                margins: -4
                            }
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.services.wm.focusWorkspace(hWsPill.wsId, root.screenNameKey)
                        }
                    }
                }
            }

            Column {
                id: wsColumn

                visible: root.vertical
                spacing: workspaceTrack.gap

                Repeater {
                    model: root.vertical ? root.workspaceIds.length : 0

                    Rectangle {
                        id: vWsPill

                        required property int index

                        readonly property int wsId: Number(root.workspaceIds[vWsPill.index] ?? (vWsPill.index + 1))
                        readonly property bool active: vWsPill.wsId === root.activeWorkspaceId
                        readonly property bool occupied: !vWsPill.active && root.isWorkspaceOccupied(vWsPill.wsId)
                        property real pillLen: vWsPill.active ? barBody.activePillLen : barBody.dotThick

                        width: barBody.dotThick
                        height: vWsPill.pillLen
                        radius: barBody.dotThick / 2
                        color: vWsPill.active ? pal.fg : (vWsPill.occupied ? pal.grey : pal.s3)

                        Behavior on pillLen {
                            enabled: root.visible

                            NumberAnimation {
                                duration: pal.glideMs
                                easing.type: Easing.OutQuart
                            }
                        }

                        Behavior on color {
                            enabled: root.visible

                            ColorAnimation {
                                duration: pal.glideMs
                            }
                        }

                        MouseArea {
                            anchors {
                                fill: parent
                                margins: -4
                            }
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.services.wm.focusWorkspace(vWsPill.wsId, root.screenNameKey)
                        }
                    }
                }
            }
        }

        // 3. Focused window title (horizontal bar, clipped cleanly before center clock).
        Item {
            id: windowTitleSlot

            readonly property int startX: workspaceTrack.x + workspaceTrack.width + 16
            readonly property int availW: Math.max(0, centerClock.x - 16 - startX)

            visible: !root.vertical && availW >= 64 && root.activeWindowTitle !== ""
            x: startX
            y: 0
            width: availW
            height: barBody.height
            clip: true

            GlyphLabel {
                anchors {
                    left: parent.left
                    right: parent.right
                    verticalCenter: parent.verticalCenter
                }
                text: root.activeWindowTitle
                px: barBody.metaPx
                color: pal.grey
                elide: Text.ElideRight
            }
        }

        // 4. Center Doto clock + localized short date; click toggles notifications/calendar drawer.
        Item {
            objectName: "menu:clock"
            id: centerClock

            anchors.centerIn: parent
            width: root.vertical ? vClockCol.implicitWidth : hClockRow.implicitWidth
            height: root.vertical ? vClockCol.implicitHeight : hClockRow.implicitHeight

            Row {
                id: hClockRow

                visible: !root.vertical
                spacing: 10

                GlyphNum {
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.options?.timeText(root.seconds ? secondClock.date : root.services.clock.date, root.seconds) ?? String(root.services?.clock?.timeText ?? "00:00")
                    px: barBody.clockPx
                    color: root.notificationsOpen ? pal.accent : pal.fg
                }

                GlyphLabel {
                    visible: barBody.width >= 440
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.shortDateText
                    px: barBody.metaPx
                    color: pal.grey
                }
            }

            Column {
                id: vClockCol

                visible: root.vertical
                spacing: 2

                GlyphNum {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: String(root.services?.clock?.hours ?? 0).padStart(2, "0")
                    px: barBody.clockPx
                    color: root.notificationsOpen ? pal.accent : pal.fg
                }

                GlyphNum {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: String(root.services?.clock?.minutes ?? 0).padStart(2, "0")
                    px: barBody.clockPx
                    color: root.notificationsOpen ? pal.accent : pal.fg
                }

                GlyphLabel {
                    anchors.horizontalCenter: parent.horizontalCenter
                    topPadding: 4
                    text: root.shortDateText
                    px: Math.max(8, barBody.metaPx - 1)
                    color: pal.grey
                }
            }

            MouseArea {
                anchors {
                    fill: parent
                    margins: -4
                }
                cursorShape: Qt.PointingHandCursor
                onClicked: root.bus.toggle("notifications", root.screenNameKey)
            }
        }

        // 5. Right / bottom status tray cluster
        Item {
            id: statusTray

            readonly property int itemGap: Math.max(10, Math.round(barBody.span * 0.42))

            x: root.vertical ? Math.round((barBody.width - width) / 2) : Math.max(0, barBody.width - width - barBody.edgePad)
            y: root.vertical ? Math.max(0, barBody.height - height - barBody.edgePad) : Math.round((barBody.height - height) / 2)
            width: root.vertical ? barBody.width : trayFlow.implicitWidth
            height: root.vertical ? trayCol.implicitHeight : barBody.height

            // Horizontal layout
            Row {
                id: trayFlow

                visible: !root.vertical
                anchors.verticalCenter: parent.verticalCenter
                spacing: statusTray.itemGap

                // Quick-settings group: network + bluetooth + audio + battery
                Row {
                    id: quickCluster

                    anchors.verticalCenter: parent.verticalCenter
                    spacing: Math.max(8, Math.round(statusTray.itemGap * 0.85))

                    HoverHandler {
                        onHoveredChanged: root.bus.emit("slot.soon", root.screenNameKey, { slot: "quickSettings", soon: hovered })
                    }

                    // Dot-matrix 6-dot Wi-Fi fan (1 bottom + 2 mid + 3 top arc)
                    Item {
                        objectName: "menu:network"
                        width: 16
                        height: 16
                        anchors.verticalCenter: parent.verticalCenter

                        NetworkMark {
                            anchors.centerIn: parent
                        }

                        MouseArea {
                            anchors { fill: parent; margins: -3 }
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.bus.toggle("quickSettings", root.screenNameKey)
                        }
                    }

                    // Bluetooth 5-dot diamond (shown only when adapter is present)
                    Item {
                        visible: root.btAvailable
                        width: 10
                        height: 12
                        anchors.verticalCenter: parent.verticalCenter

                        readonly property color btDotColor: !root.btEnabled
                            ? pal.s3
                            : (root.btConnectedCount > 0 ? pal.fg : pal.grey)

                        Rectangle { x: 4; y: 1; width: 2; height: 2; radius: 1; color: parent.btDotColor }
                        Rectangle { x: 1; y: 5; width: 2; height: 2; radius: 1; color: parent.btDotColor }
                        Rectangle { x: 4; y: 5; width: 2; height: 2; radius: 1; color: root.btConnectedCount > 0 ? pal.fg : pal.s3 }
                        Rectangle { x: 7; y: 5; width: 2; height: 2; radius: 1; color: parent.btDotColor }
                        Rectangle { x: 4; y: 9; width: 2; height: 2; radius: 1; color: parent.btDotColor }

                        MouseArea {
                            anchors { fill: parent; margins: -3 }
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.bus.toggle("quickSettings", root.screenNameKey)
                        }
                    }

                    // Audio speaker + wave dots; mouse wheel adjusts volume, middle click mutes
                    Item {
                        objectName: "menu:sound"
                        width: 15
                        height: 12
                        anchors.verticalCenter: parent.verticalCenter

                        Rectangle {
                            x: 0
                            y: 4
                            width: 3
                            height: 4
                            radius: 1
                            color: root.audioMuted ? pal.grey : pal.fg
                        }

                        Rectangle {
                            x: 3
                            y: 2
                            width: 3
                            height: 8
                            radius: 1.5
                            color: root.audioMuted ? pal.grey : pal.fg
                        }

                        // Mute indicator (Nothing Red) or 2 volume level dots
                        Rectangle {
                            visible: root.audioMuted
                            x: 9
                            y: 4
                            width: 4
                            height: 4
                            radius: 2
                            color: pal.accent
                        }

                        Rectangle {
                            visible: !root.audioMuted
                            x: 8
                            y: 5
                            width: 2
                            height: 2
                            radius: 1
                            color: root.audioVolume > 0.05 ? pal.fg : pal.s3
                        }

                        Rectangle {
                            visible: !root.audioMuted
                            x: 12
                            y: 3
                            width: 2
                            height: 6
                            radius: 1
                            color: root.audioVolume > 0.55 ? pal.fg : pal.s3
                        }

                        HoverHandler {
                            id: hAudioHover
                        }

                        WheelHandler {
                            id: hAudioWheel

                            property int scrollAccum: 0

                            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                            onWheel: event => {
                                const raw = event.angleDelta.y !== 0 ? event.angleDelta.y : event.angleDelta.x;
                                const res = root.accumulateWheelSteps(hAudioWheel.scrollAccum, raw);
                                hAudioWheel.scrollAccum = res.accum;
                                if (res.steps !== 0)
                                    root.stepVolume(res.steps * 0.05);
                                event.accepted = true;
                            }
                        }

                        MouseArea {
                            anchors { fill: parent; margins: -3 }
                            acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                            cursorShape: Qt.PointingHandCursor
                            onClicked: mouse => {
                                if (mouse.button === Qt.MiddleButton && root.services?.audio)
                                    root.services.audio.toggleMute();
                                else
                                    root.bus.toggle("quickSettings", root.screenNameKey);
                            }
                        }
                    }

                    // Battery capsule + fixed-width "100" label (zero idle timers)
                    Item {
                        objectName: "menu:battery"
                        visible: root.hasBattery
                        anchors.verticalCenter: parent.verticalCenter
                        width: batRow.implicitWidth
                        height: 14

                        Row {
                            id: batRow

                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 5

                            // Charging dot
                            Rectangle {
                                visible: root.batteryCharging
                                anchors.verticalCenter: parent.verticalCenter
                                width: 4
                                height: 4
                                radius: 2
                                color: pal.fg
                            }

                            // Backup power: the one red point, and the minutes in place of the percent
                            Rectangle {
                                visible: root.backup
                                anchors.verticalCenter: parent.verticalCenter
                                width: 7
                                height: 7
                                radius: 3.5
                                color: pal.danger
                            }

                            Rectangle {
                                visible: !root.backup
                                anchors.verticalCenter: parent.verticalCenter
                                width: 22
                                height: 11
                                radius: 5.5
                                color: "transparent"
                                border {
                                    width: 1.5
                                    color: pal.grey
                                }

                                Rectangle {
                                    x: 2.5
                                    y: 2.5
                                    width: Math.max(2, Math.round((parent.width - 5) * (root.batteryPercent / 100)))
                                    height: parent.height - 5
                                    radius: 3
                                    color: root.batteryLow ? pal.danger : pal.fg
                                }
                            }

                            GlyphLabel {
                                anchors.verticalCenter: parent.verticalCenter
                                width: root.backup ? undefined : fullBatteryMeasure.implicitWidth
                                horizontalAlignment: Text.AlignHCenter
                                text: root.backup ? root.reserve.shortText.replace(/m$/, " min").toUpperCase() : String(root.batteryPercent)
                                px: barBody.metaPx
                                color: root.batteryLow && !root.backup ? pal.danger : pal.fg
                            }

                            GlyphLabel {
                                id: fullBatteryMeasure

                                visible: false
                                text: "100"
                                px: barBody.metaPx
                            }
                        }

                        MouseArea {
                            anchors { fill: parent; margins: -3 }
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.openBattery()
                        }
                    }
                }

                // Power profile 3-tick selector (shown on battery systems; click cycles profile)
                Item {
                    visible: root.hasBattery
                    anchors.verticalCenter: parent.verticalCenter
                    width: 13
                    height: 12

                    Row {
                        anchors.centerIn: parent
                        spacing: 2

                        Repeater {
                            model: 3

                            Rectangle {
                                required property int index

                                anchors.bottom: parent.bottom
                                width: 2.5
                                height: 5 + index * 3
                                radius: 1.25
                                color: index <= root.powerProfileRank ? pal.fg : pal.s3
                            }
                        }
                    }

                    MouseArea {
                        anchors { fill: parent; margins: -3 }
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.cyclePowerProfile()
                    }
                }

                RecordMark {
                    anchors.verticalCenter: parent.verticalCenter
                }

                AwakeMark {
                    anchors.verticalCenter: parent.verticalCenter
                }

                EjectMark {
                    anchors.verticalCenter: parent.verticalCenter
                }

                ClipboardMark {
                    anchors.verticalCenter: parent.verticalCenter
                }

                LayoutMark {
                    anchors.verticalCenter: parent.verticalCenter
                }

                // Notifications / DND indicator (click opens notifications)
                Item {
                    objectName: "menu:bell"
                    anchors.verticalCenter: parent.verticalCenter
                    width: 13
                    height: 13

                    Rectangle {
                        anchors.centerIn: parent
                        width: 11
                        height: 11
                        radius: 5.5
                        color: "transparent"
                        border {
                            width: 1.5
                            color: root.dndEnabled ? pal.mute : (root.unreadCount > 0 ? pal.fg : pal.grey)
                        }
                    }

                    // DND slash or unread red center dot
                    Rectangle {
                        visible: root.dndEnabled
                        anchors.centerIn: parent
                        width: 9
                        height: 1.5
                        rotation: -45
                        color: pal.mute
                    }

                    Rectangle {
                        visible: !root.dndEnabled && root.unreadCount > 0
                        anchors.centerIn: parent
                        width: 4
                        height: 4
                        radius: 2
                        color: pal.accent
                    }

                    MouseArea {
                        anchors { fill: parent; margins: -3 }
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.bus.toggle("notifications", root.screenNameKey)
                    }
                }

                // Power trigger emblem (broken top circle + 12 o'clock stem)
                Item {
                    id: powerTrigger

                    anchors.verticalCenter: parent.verticalCenter
                    width: 15
                    height: 15

                    readonly property color powerInk: root.powerOpen
                        ? pal.accent
                        : (powerHover.containsMouse ? pal.fg : pal.grey)

                    Rectangle {
                        anchors.centerIn: parent
                        width: 13
                        height: 13
                        radius: 6.5
                        color: "transparent"
                        border {
                            width: 1.5
                            color: powerTrigger.powerInk
                        }
                    }

                    // Mask gap at 12 o'clock + stem
                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: 0
                        width: 5
                        height: 5
                        color: barBody.color
                    }

                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: 0
                        width: 1.5
                        height: 6
                        radius: 0.75
                        color: powerTrigger.powerInk
                    }

                    MouseArea {
                        id: powerHover

                        anchors { fill: parent; margins: -3 }
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onContainsMouseChanged: root.bus.emit("slot.soon", root.screenNameKey, { slot: "power", soon: containsMouse })
                        onClicked: root.bus.toggle("power", root.screenNameKey)
                    }
                }
            }

            // Vertical tray fallback when tokens.position === "left"
            Column {
                id: trayCol

                visible: root.vertical
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: statusTray.itemGap

                // Quick settings dot-cluster trigger
                Item {
                    objectName: "menu:network"
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 14
                    height: 12

                    NetworkMark {
                        anchors.centerIn: parent
                    }

                    HoverHandler {
                        id: vQuickHover

                        onHoveredChanged: root.bus.emit("slot.soon", root.screenNameKey, { slot: "quickSettings", soon: hovered })
                    }

                    WheelHandler {
                        id: vQuickWheel

                        property int scrollAccum: 0

                        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                        onWheel: event => {
                            const raw = event.angleDelta.y !== 0 ? event.angleDelta.y : event.angleDelta.x;
                            const res = root.accumulateWheelSteps(vQuickWheel.scrollAccum, raw);
                            vQuickWheel.scrollAccum = res.accum;
                            if (res.steps !== 0)
                                root.stepVolume(res.steps * 0.05);
                            event.accepted = true;
                        }
                    }

                    MouseArea {
                        anchors { fill: parent; margins: -4 }
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.bus.toggle("quickSettings", root.screenNameKey)
                    }
                }

                // Vertical battery capsule
                Rectangle {
                    objectName: "menu:battery"
                    visible: root.hasBattery && !root.backup
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 11
                    height: 22
                    radius: 5.5
                    color: "transparent"
                    border { width: 1.5; color: pal.grey }

                    Rectangle {
                        x: 2.5
                        width: parent.width - 5
                        height: Math.max(2, Math.round((parent.height - 5) * (root.batteryPercent / 100)))
                        y: parent.height - 2.5 - height
                        radius: 3
                        color: root.batteryLow ? pal.danger : pal.fg
                    }
                }

                Column {
                    visible: root.backup
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 4

                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: 7
                        height: 7
                        radius: 3.5
                        color: pal.danger
                    }
                    GlyphLabel {
                        text: root.reserve?.shortText ?? ""
                        px: 11
                        color: pal.fg

                        MouseArea {
                            anchors { fill: parent; margins: -6 }
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.openBattery()
                        }
                    }
                }

                RecordMark {
                    anchors.horizontalCenter: parent.horizontalCenter
                }

                AwakeMark {
                    anchors.horizontalCenter: parent.horizontalCenter
                }

                EjectMark {
                    anchors.horizontalCenter: parent.horizontalCenter
                }

                ClipboardMark {
                    anchors.horizontalCenter: parent.horizontalCenter
                }

                LayoutMark {
                    anchors.horizontalCenter: parent.horizontalCenter
                }

                // Vertical power button
                Item {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 15
                    height: 15

                    Rectangle {
                        anchors.centerIn: parent
                        width: 13
                        height: 13
                        radius: 6.5
                        color: "transparent"
                        border { width: 1.5; color: root.powerOpen ? pal.accent : pal.grey }
                    }

                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: 0
                        width: 5
                        height: 5
                        color: barBody.color
                    }

                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: 0
                        width: 1.5
                        height: 6
                        radius: 0.75
                        color: root.powerOpen ? pal.accent : pal.grey
                    }

                    MouseArea {
                        anchors { fill: parent; margins: -4 }
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onContainsMouseChanged: root.bus.emit("slot.soon", root.screenNameKey, { slot: "power", soon: containsMouse })
                        onClicked: root.bus.toggle("power", root.screenNameKey)
                    }
                }
            }
        }
    }

    // While a program records the screen, ours or another: its name and time, and a click ends it
    component RecordMark: Item {
        visible: (root.services?.capture?.marks ?? []).length > 0
        width: root.vertical ? 14 : recRow.implicitWidth
        height: 14

        Row {
            id: recRow

            anchors.centerIn: parent
            spacing: 5

            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: 9
                height: 9
                radius: recArea.containsMouse ? 1 : 4.5
                color: pal.danger
            }

            GlyphLabel {
                visible: !root.vertical
                anchors.verticalCenter: parent.verticalCenter
                text: {
                    const marks = root.services?.capture?.marks ?? [];
                    return marks.length > 1 ? String(marks.length) : marks[0]?.time || marks[0]?.name || "";
                }
                px: 11
                color: pal.fg
            }
        }

        MouseArea {
            id: recArea

            anchors { fill: parent; margins: -3 }
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.services.capture.stopMark()
        }
    }

    // While the machine is kept awake: the time left. Click: ends it, right click: its settings
    component AwakeMark: Item {
        objectName: "awakeMark"
        visible: Boolean(root.services?.power?.awake)
        width: root.vertical ? 14 : awakeRow.implicitWidth
        height: root.vertical ? awakeColumn.implicitHeight : 14

        Row {
            id: awakeRow

            visible: !root.vertical
            anchors.centerIn: parent
            spacing: 5

            DotIcon {
                anchors.verticalCenter: parent.verticalCenter
                name: "awake"
                size: 14
                color: awakeArea.containsMouse ? pal.fg : pal.grey
            }

            GlyphLabel {
                visible: text !== ""
                anchors.verticalCenter: parent.verticalCenter
                text: root.services?.power?.awakeLeft ?? ""
                px: 11
                color: pal.fg
            }
        }

        Column {
            id: awakeColumn

            visible: root.vertical
            anchors.centerIn: parent
            spacing: 3

            DotIcon {
                anchors.horizontalCenter: parent.horizontalCenter
                name: "awake"
                size: 14
                color: awakeArea.containsMouse ? pal.fg : pal.grey
            }

            GlyphLabel {
                visible: text !== ""
                anchors.horizontalCenter: parent.horizontalCenter
                text: root.services?.power?.awakeLeft ?? ""
                px: 8
                color: pal.fg
            }
        }

        MouseArea {
            id: awakeArea

            anchors { fill: parent; margins: -3 }
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            cursorShape: Qt.PointingHandCursor
            onClicked: mouse => {
                if (mouse.button === Qt.RightButton)
                    root.services.session.openSettings("power");
                else
                    root.services.power.keepAwake(-1);
            }
        }
    }

    // The keyboard layout, with more than one. Click: all of them
    component LayoutMark: GlyphLabel {
        objectName: "menu:language"
        visible: (root.services?.layouts?.list.length ?? 0) > 1
        text: root.services?.layouts?.active?.mark ?? ""
        px: root.vertical ? 8 : 11
        color: layoutArea.containsMouse ? pal.fg : pal.grey

        MouseArea {
            id: layoutArea

            anchors { fill: parent; margins: -3 }
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.bus.toggle("layouts", root.screenNameKey)
        }
    }

    // Click: the clipboard history. Right click: its menu
    // Only while there is a drive to take out: leads to the page with Eject
    component EjectMark: Item {
        visible: (root.services?.devices?.drives.length ?? 0) > 0
        width: 14
        height: 14

        DotIcon {
            anchors.centerIn: parent
            name: "eject"
            size: 14
            color: ejectArea.containsMouse ? pal.fg : pal.grey
        }

        MouseArea {
            id: ejectArea

            anchors { fill: parent; margins: -3 }
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.services.session.openSettings("storage")
        }
    }

    component ClipboardMark: Item {
        id: clipMark

        visible: Boolean(root.services?.taskbar?.get("clipboard")) && Boolean(root.services?.clipboard?.available)
        width: 14
        height: 14

        DotIcon {
            anchors.centerIn: parent
            name: "clipboard"
            size: 14
            color: clipArea.containsMouse ? pal.fg : pal.grey
            opacity: root.services?.clipboard?.paused ? 0.5 : 1
        }

        MouseArea {
            id: clipArea

            anchors { fill: parent; margins: -3 }
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            cursorShape: Qt.PointingHandCursor
            onClicked: mouse => {
                const at = clipMark.mapToItem(null, clipMark.width / 2, clipMark.height / 2);
                const edge = root.reservedSize + 8;
                root.services.clipboard.place = {
                    x: root.vertical ? edge : at.x,
                    y: root.vertical ? at.y : edge,
                    side: root.vertical ? "left" : "top",
                    menu: mouse.button === Qt.RightButton
                };
                root.bus.toggle("clipboard", root.screenNameKey);
            }
        }

        LazyLoader {
            active: clipArea.containsMouse

            PopupWindow {
                visible: true
                color: "transparent"
                implicitWidth: tip.implicitWidth + 24
                implicitHeight: 28
                anchor {
                    // qmllint disable incompatible-type
                    item: clipMark
                    edges: root.vertical ? Edges.Right : Edges.Bottom
                    gravity: root.vertical ? Edges.Right : Edges.Bottom
                    // qmllint enable incompatible-type
                    margins.top: root.vertical ? 0 : -8
                }

                Rectangle {
                    anchors.fill: parent
                    radius: 14
                    color: pal.s1
                    border { width: 1; color: pal.s3 }

                    GlyphLabel {
                        id: tip

                        anchors.centerIn: parent
                        text: root.services.i18n.tr(root.services.clipboard.paused ? "Clipboard history (paused)" : "Clipboard history")
                        px: 11
                        color: pal.fg
                    }
                }
            }
        }
    }

    // The fan with as many dots as the signal has, or another picture (netGlyph)
    component NetworkMark: Item {
        id: mark

        readonly property color tier1: root.netConnected ? pal.fg : pal.grey
        readonly property color tier2: (root.netConnected && root.netStrength >= 35) ? pal.fg : pal.s3
        readonly property color tier3: (root.netConnected && root.netStrength >= 70) ? pal.fg : pal.s3

        width: 14
        height: 12

        DotIcon {
            anchors.centerIn: parent
            visible: root.netGlyph !== ""
            name: root.netGlyph
            size: 16
            color: root.netConnected ? pal.fg : pal.grey
            accentColor: pal.accent
        }

        Item {
            anchors.fill: parent
            visible: root.netGlyph === ""

            Rectangle { x: 6; y: 9; width: 2; height: 2; radius: 1; color: mark.tier1 }
            Rectangle { x: 3; y: 5; width: 2; height: 2; radius: 1; color: mark.tier2 }
            Rectangle { x: 9; y: 5; width: 2; height: 2; radius: 1; color: mark.tier2 }
            Rectangle { x: 0; y: 2; width: 2; height: 2; radius: 1; color: mark.tier3 }
            Rectangle { x: 6; y: 1; width: 2; height: 2; radius: 1; color: mark.tier3 }
            Rectangle { x: 12; y: 2; width: 2; height: 2; radius: 1; color: mark.tier3 }
        }
    }
}
