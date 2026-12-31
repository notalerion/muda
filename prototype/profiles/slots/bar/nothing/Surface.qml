// SPDX-License-Identifier: GPL-3.0-or-later
// From: upstream/glyph-rice/config/quickshell/glyph/bar/Bar.qml
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Wayland
import ".."
import "../../../styles/nothing"
import "../../../styles/nothing/glyph"
import "../../taskView/nothing"
import "../menu.js" as Menu
import qs.pieces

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
    readonly property int reportedExclusiveZone: root.committed && root.shown ? root.reservedSize : 0

    readonly property string screenNameKey: root.screen ? root.screen.name : ""
    readonly property var options: root.services?.taskbar ?? null
    readonly property bool vert: Theme.barAt !== "top"
    readonly property bool docked: root.options?.get("shape") === "full"
    readonly property int thickness: ({ small: 52, large: 76 })[root.options?.get("height")] ?? Number(root.tokens?.thickness ?? 64)
    readonly property int margin: root.docked ? 0 : root.options?.get("margin") ?? 14
    readonly property int corner: root.docked ? 0 : Math.min(root.thickness / 2, root.options?.get("radius") ?? 32)
    readonly property int reservedSize: root.shown ? Math.ceil((root.thickness + root.margin) * stage.s) : 1
    readonly property bool shown: !(root.options?.get("hiddenScreens") ?? []).includes(root.screenNameKey)

    readonly property var look: root.options?.lookFor(root.screenNameKey, root.launcherOpen ? "launcher" : root.taskViewOpen ? "taskView" : "", root.services?.power?.saver || root.powerProfile === "power-saver") ?? null
    readonly property bool plainLook: !root.look || root.look.look === "normal" || root.look.look === "acrylic"
    readonly property bool styleDark: String(root.tokens?.mode ?? "dark") !== "light"
    readonly property bool dark: root.options?.darkOn(root.screenNameKey, root.look, root.styleDark) ?? root.styleDark

    property bool taskViewOpen: false
    property bool launcherOpen: false
    readonly property bool recording: (root.services?.capture?.marks ?? []).length > 0

    readonly property int activeWorkspaceId: Number(root.services?.wm?.activeWorkspaceFor?.(root.screenNameKey)) || Number(root.services?.wm?.activeWorkspaceId) || 1
    readonly property var workspaceIds: (root.services?.wm?.desktopsFor?.(root.screenNameKey).map(d => d.id) ?? root.services?.wm?.workspaces ?? [1]).slice(0, 10)
    readonly property int dotCount: Math.max(6, root.workspaceIds.length)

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
        const known = String((rawApp !== "" ? root.services?.apps?.identity?.(rawApp)?.name : "") ?? "");
        const shortApp = known !== "" && known !== rawApp ? known : rawApp.includes(".") ? rawApp.split(".").pop() : rawApp;
        if (shortApp !== "" && rawTitle !== "" && rawTitle.toLowerCase() !== shortApp.toLowerCase())
            return `${shortApp} · ${rawTitle}`;
        return rawTitle !== "" ? rawTitle : shortApp;
    }

    readonly property bool hasBattery: Boolean(root.services?.power?.hasBattery)
    readonly property real charge: Math.max(0, Math.min(1, Number(root.services?.power?.batteryPercent ?? 100) / 100))
    readonly property bool batteryCharging: Boolean(root.services?.power?.charging)
    readonly property bool batteryLow: !root.batteryCharging && root.charge < 0.15
    readonly property var reserve: root.services?.power?.reserve ?? null
    readonly property bool backup: Boolean(root.reserve?.on)

    readonly property string powerProfile: String(root.services?.power?.profile ?? "balanced")
    readonly property var modes: [
        { id: "power-saver", name: root.tr("saver"), what: root.tr("Less power, more hours") },
        { id: "balanced", name: root.tr("balanced"), what: root.tr("As much as the work needs") },
        { id: "performance", name: root.tr("max"), what: root.tr("All this computer can do") }
    ].filter(m => m.id !== "performance" || root.services?.power?.hasPerformanceProfile)
    readonly property int mode: Math.max(0, root.modes.findIndex(m => m.id === root.powerProfile))

    readonly property bool netConnected: Boolean(root.services?.network?.connected)
    readonly property bool wifiEnabled: root.services?.network?.wifiEnabled !== false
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
    readonly property bool netStrong: Number(root.services?.network?.strength ?? 100) >= 50
    readonly property bool audioMuted: Boolean(root.services?.audio?.muted)

    readonly property bool clock24: !root.options?.get("hours12")
    readonly property bool seconds: Boolean(root.options?.get("seconds"))
    readonly property date now: root.seconds ? secondClock.date : root.services?.clock?.date ?? new Date()

    function tr(text: string): string {
        return root.services?.i18n?.tr(text) ?? text;
    }

    function toggle(slot: string): void {
        root.bus.toggle(slot, root.screenNameKey);
    }

    function setMode(index: int): void {
        root.services.power.setProfile(root.modes[index].id);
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

    function partAt(x: real, y: real): string {
        let item = pill;
        let at = root.vert ? Qt.point(pill.width / 2, y) : Qt.point(x, pill.height / 2);
        let part = "bar";
        for (let next = item.childAt(at.x, at.y); next; next = item.childAt(at.x, at.y)) {
            at = item.mapToItem(next, at.x, at.y);
            item = next;
            if (item.objectName.startsWith("menu:"))
                part = item.objectName.slice(5);
        }
        return part;
    }

    function openClipboard(item: Item, menu: bool): void {
        const at = item.mapToItem(null, item.width / 2, item.height / 2);
        const edge = root.reservedSize + 8;
        root.services.clipboard.place = { x: root.vert ? edge : at.x, y: root.vert ? at.y : edge, side: root.vert ? "left" : "top", menu: menu };
        root.toggle("clipboard");
    }

    readonly property list<string> signs: ["widgets", "record", "awake", "focus", "eject", "clipboard", "layout", "network", "bluetooth", "sound", "notes", "battery", "mode", "power"]
    readonly property var hidden: ({
        widgets: !root.services?.widgets?.engine,
        record: !root.recording,
        awake: !root.services?.power?.awake,
        focus: !root.services?.notifications?.focusText,
        eject: !root.services?.devices?.drives?.length,
        clipboard: !root.options?.get("clipboard") || !root.services?.clipboard?.available,
        layout: !((root.services?.layouts?.list?.length ?? 0) > 1),
        bluetooth: !root.services?.bluetooth?.available,
        battery: !root.hasBattery,
        mode: !root.services?.power?.hasProfiles
    })
    readonly property var pictures: ({
        widgets: widgetsC, record: recordC, awake: awakeC, focus: focusC, eject: ejectC, clipboard: clipboardC, layout: layoutC, network: networkC,
        bluetooth: bluetoothC, sound: soundC, notes: notesC, battery: batteryC, mode: modeC, power: powerC
    })
    readonly property var menus: ({ layout: "language", network: "network", sound: "sound", notes: "bell", battery: "battery", mode: "battery" })
    readonly property var opens: ({ widgets: "widgets", focus: "notifications", network: "quickSettings", bluetooth: "quickSettings", sound: "quickSettings", power: "power" })
    readonly property var presses: ({
        widgets: () => root.toggle("widgets"),
        record: () => root.services.capture.stopMark(),
        focus: () => root.toggle("notifications"),
        eject: sign => {
            const at = sign.mapToItem(pill, 0, 0);
            barMenu.open(pill, root.vert ? pill.width + 6 : at.x, root.vert ? at.y : pill.height + 6, root.driveRows());
        },
        layout: () => root.toggle("layouts"),
        network: () => root.toggle("quickSettings"),
        bluetooth: () => root.toggle("quickSettings"),
        sound: () => root.toggle("quickSettings"),
        notes: () => root.toggle("notifications"),
        battery: () => root.backup ? root.reserve.togglePanel(root.screenNameKey, root.vert ? "left" : "top") : root.toggle("quickSettings"),
        mode: () => root.setMode((root.mode + 1) % root.modes.length),
        power: () => root.toggle("power")
    })
    readonly property var tips: ({
        widgets: () => root.tr("Widgets"),
        record: () => `${root.tr("Stop recording")} · ${root.services.capture.marksText}`,
        awake: () => root.services.power.awakeLeft ? `${root.tr("Stays awake")} · ${root.services.power.awakeLeft}` : root.tr("Stays awake"),
        focus: () => root.tr(root.services.notifications.onBreak ? "Break" : "Focus session"),
        eject: () => root.services.devices.drives.map(d => d.name).join(" · "),
        clipboard: () => root.tr(root.services.clipboard.paused ? "Clipboard history (paused)" : "Clipboard history"),
        layout: () => root.services.layouts.active?.name ?? root.tr("Keyboard layout"),
        network: () => {
            const net = root.services.network;
            const name = net.type === "ethernet" ? root.tr("Ethernet") : net.ssid || root.tr("Wi-Fi");
            return root.netConnected && net.online !== false ? name : `${root.netConnected ? name : root.tr("Network")} · ${net.internetText}`;
        },
        bluetooth: () => {
            const near = root.services.bluetooth;
            const names = near.enabled ? near.devices.filter(d => d.connected).map(d => d.name) : [];
            return names.length > 0 ? names.join(" · ") : `${root.tr("Bluetooth")} · ${root.tr(near.enabled ? "Not connected" : "Off")}`;
        },
        sound: () => root.audioMuted ? root.tr("Muted") : `${root.tr("Volume")} · ${Math.round(root.services.audio.volume * 100)}%`,
        notes: () => {
            const count = Number(root.services.notifications.count ?? 0);
            const said = count === 0 ? root.tr("No notifications") : count === 1 ? root.tr("1 notification") : root.tr("%1 notifications").arg(count);
            return root.services.notifications.dnd ? `${said} · ${root.tr("Do not disturb")}` : said;
        },
        battery: () => root.backup ? [root.tr("Backup power"), root.reserve.leftText, ...(root.services.brightness.canSet(root.screenNameKey) ? [root.tr("Wheel: brightness")] : [])].join(" · ") : "",
        power: () => root.tr("Power")
    })
    property string under: ""
    property point tipAt
    property bool tipOn: false
    readonly property string tipText: {
        const tell = root.tipOn && !root.hidden[root.under] ? root.tips[root.under] : null;
        return tell ? tell() : "";
    }

    onUnderChanged: {
        root.tipOn = false;
        if (root.under !== "")
            tipSoon.restart();
        else
            tipSoon.stop();
    }

    function hideTip(): void {
        tipSoon.stop();
        root.tipOn = false;
    }

    Timer { id: tipSoon; interval: 500; onTriggered: root.tipOn = !barMenu.active }

    function driveRows(): var {
        const dev = root.services.devices;
        const tr = root.services.i18n.tr;
        return [].concat(...dev.drives.map((d, i) => [
            ...(i > 0 ? [{ type: "separator" }] : []),
            ...d.volumes.map(v => ({ text: `${tr("Open %1").arg(dev.title(v, d))}  ${dev.size(v)}`, action: () => dev.open(v.device) })),
            { text: dev.ejecting === d.id ? tr("Do not take it out yet") : tr("Eject %1").arg(d.name), action: () => dev.eject(d.id) }
        ]));
    }

    readonly property var programs: root.shown && root.options?.get("programs") ? root.options.programsOn(root.screenNameKey) : []
    property string programKey: ""
    property string programShown: ""
    property bool programCard: false
    property Item programDrag: null
    property point programAt
    readonly property bool programHot: root.programCard || root.programDrag !== null || root.programKey !== ""
    readonly property var programOpen: root.programs.find(p => p.key === root.programShown) ?? null

    function pointProgram(key: string, at: point): void {
        root.programKey = key;
        root.programAt = at;
        if (root.programShown !== "")
            root.programShown = key;
        else if (root.options.get("previews"))
            programSoon.restart();
    }

    function dragProgram(over: Item): void {
        if (over.containsDrag)
            root.programDrag = over;
        else if (root.programDrag === over)
            root.programDrag = null;
    }

    onProgramHotChanged: root.programHot ? programLate.stop() : programLate.restart()

    Timer { id: programSoon; interval: root.options?.get("previewDelay") ?? 400; onTriggered: root.programShown = root.programKey }
    Timer { id: programLate; interval: 300; onTriggered: root.programShown = "" }

    SystemClock {
        id: secondClock

        enabled: root.seconds && root.shown && root.committed && !root.services?.session?.locked
        precision: SystemClock.Seconds
    }

    visible: root.committed
    color: "transparent"
    implicitWidth: root.reservedSize
    implicitHeight: root.reservedSize

    anchors {
        top: true
        left: true
        right: !root.vert
        bottom: root.vert
    }

    WlrLayershell.namespace: "muda-proto-bar-nothing"
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.exclusionMode: ExclusionMode.Normal
    WlrLayershell.exclusiveZone: root.reportedExclusiveZone

    Component.onCompleted: {
        root.launcherOpen = Boolean(root.bus?.isOpen?.("launcher", root.screenNameKey));
        root.syncOccupied();
    }

    Skin {
        tokens: root.tokens
        services: root.services
    }

    GlyphPalette {
        id: colours

        tokens: root.dark === root.styleDark ? root.tokens : Object.assign({}, root.tokens, { mode: root.dark ? "dark" : "light" })
    }

    Connections {
        target: root.bus

        function onSlotOpenChanged(slot: string, screenName: string, isOpen: bool): void {
            if (screenName !== "" && screenName !== root.screenNameKey)
                return;
            if (isOpen)
                root.hideTip();
            if (slot === "taskView")
                root.taskViewOpen = isOpen;
            else if (slot === "launcher")
                root.launcherOpen = isOpen;
        }
    }

    Stage {
        id: stage

        screen: root.screen

        Rectangle {
            id: pill

            x: root.margin
            y: root.margin
            width: root.vert ? root.thickness : parent.width - root.margin * 2
            height: root.vert ? parent.height - root.margin * 2 : root.thickness
            radius: root.corner
            visible: root.shown
            color: {
                if (root.plainLook)
                    return colours.s1;
                const c = Qt.color(root.look.color);
                return Theme.fade(c, root.look.look === "clear" ? 0 : root.look.look === "opaque" ? 1 : root.look.strength);
            }
            border { width: root.options?.get("line") === false ? 0 : 1; color: colours.s2 }

            Notch {
                onNotch: d => root.stepWorkspace(-d)
            }

            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.RightButton
                onClicked: event => barMenu.open(pill, root.vert ? pill.width + 6 : event.x, root.vert ? event.y : pill.height + 6,
                    Menu.items(root.partAt(event.x, event.y), root.services, root.screenNameKey, { taskView: () => root.toggle("taskView") }))
            }

            GlyphMenu {
                id: barMenu

                pal: colours
                side: root.vert ? "left" : "top"
                onActiveChanged: root.hideTip()
            }

            Item {
                id: mark

                x: root.vert ? (parent.width - width) / 2 : 18
                y: root.vert ? 18 : (parent.height - height) / 2
                width: 34
                height: 34

                Ring { anchors.fill: parent; n: 16; dot: 3; animate: false; on: colours.fg; off: colours.s3 }
                Rectangle {
                    anchors.centerIn: parent
                    width: 9
                    height: 9
                    radius: 4.5
                    color: !root.recording ? colours.fg : Qt.colorEqual(colours.accent, colours.fg) ? colours.danger : colours.accent
                }
                HoverHandler {
                    cursorShape: Qt.PointingHandCursor
                    onHoveredChanged: root.bus.emit("slot.soon", root.screenNameKey, { slot: "launcher", soon: hovered })
                }
                TapHandler { onTapped: root.toggle("launcher") }
            }

            Pile {
                id: ws

                x: root.vert ? (parent.width - width) / 2 : mark.x + mark.width + 24
                y: root.vert ? mark.y + mark.height + 24 : (parent.height - height) / 2
                spacing: 8

                Repeater {
                    model: root.dotCount

                    Rectangle {
                        id: dot

                        required property int index
                        readonly property int desktop: root.workspaceIds[dot.index] ?? 0
                        readonly property bool on: dot.desktop === root.activeWorkspaceId
                        property real len: dot.on ? 28 : 8

                        width: root.vert ? 8 : dot.len
                        height: root.vert ? dot.len : 8
                        radius: 4
                        color: dot.on ? colours.fg : root.isWorkspaceOccupied(dot.desktop) ? colours.grey : colours.s3
                        Behavior on len { enabled: Theme.moving; NumberAnimation { duration: Theme.t; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.glide } }
                        Behavior on color { enabled: Theme.moving; ColorAnimation { duration: Theme.t } }
                        MouseArea {
                            anchors { fill: parent; margins: -6 }
                            cursorShape: Qt.PointingHandCursor
                            onClicked: dot.desktop > 0 ? root.services.wm.focusWorkspace(dot.desktop, root.screenNameKey) : root.services.wm.newDesktop(root.screenNameKey)
                        }
                    }
                }
            }

            Pile {
                id: progs

                readonly property real room: root.vert ? clk.y - ws.y - ws.height - 48 : clk.x - ws.x - ws.width - 48
                readonly property int fit: Math.max(0, Math.floor((progs.room + progs.spacing) / (26 + progs.spacing)))
                readonly property bool crowded: root.programs.length > progs.fit
                readonly property var shownKeys: root.programs.slice(0, progs.crowded ? Math.max(0, progs.fit - 1) : progs.fit).map(p => p.key)

                x: root.vert ? (parent.width - width) / 2 : ws.x + ws.width + 24
                y: root.vert ? ws.y + ws.height + 24 : (parent.height - height) / 2
                spacing: 14

                ButtonPlaces {
                    wm: root.services?.wm ?? null
                    screenName: root.screenNameKey
                    movedBy: [root.programs, progs.shownKeys, progs.x, progs.y]
                    buttons: () => progs.shownKeys.map((key, i) => ({ item: progSigns.itemAt(i), windows: root.programs.find(p => p.key === key)?.windows ?? [] }))
                }

                Repeater {
                    id: progSigns

                    model: ScriptModel { values: progs.shownKeys }

                    Item {
                        id: prog

                        required property string modelData
                        readonly property var program: root.programs.find(p => p.key === prog.modelData) ?? null

                        width: 26
                        height: 26

                        AppSign {
                            anchors.centerIn: parent
                            width: 22
                            height: 22
                            names: [prog.program?.appId ?? ""]
                            role: String(root.services?.apps?.identity?.(prog.program?.appId ?? "")?.role ?? "")
                            opacity: prog.program?.windows.every(w => w.isMinimized) ? 0.4 : 1
                        }
                        Grid {
                            x: root.vert ? -11 : (parent.width - width) / 2
                            y: root.vert ? (parent.height - height) / 2 : parent.height + 7
                            columns: root.vert ? 1 : 3
                            spacing: 3

                            Repeater {
                                model: Math.min(3, prog.program?.windows.length ?? 0)

                                Rectangle { width: 4; height: 4; radius: 2; color: prog.program?.active ? colours.fg : colours.mute }
                            }
                        }
                        HoverHandler {
                            margin: 6
                            cursorShape: Qt.PointingHandCursor
                            onHoveredChanged: {
                                if (hovered)
                                    root.pointProgram(prog.modelData, prog.mapToItem(pill, prog.width / 2, prog.height / 2));
                                else if (root.programKey === prog.modelData)
                                    root.programKey = "";
                            }
                        }
                        DragHold {
                            id: progHold

                            anchors.fill: parent
                            anchors.margins: -6
                            onContainsDragChanged: root.dragProgram(progHold)
                            onHeld: {
                                const all = prog.program?.windows ?? [];
                                if (all.length < 2) {
                                    root.options.bringWindow(all[0]);
                                    return;
                                }
                                root.programAt = prog.mapToItem(pill, prog.width / 2, prog.height / 2);
                                root.programShown = prog.modelData;
                            }
                        }
                        TapHandler {
                            margin: 6
                            onTapped: {
                                programSoon.stop();
                                root.programShown = "";
                                root.options.openProgram(prog.program);
                            }
                        }
                    }
                }
                Icon {
                    visible: progs.crowded && progs.fit > 0
                    text: "\u{F01D8}"
                    color: colours.grey
                    HoverHandler { cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: root.toggle("taskView") }
                }
            }

            Item {
                readonly property real start: root.programs.length > 0 ? 24 : 0

                x: root.vert ? (parent.width - width) / 2 : progs.x + progs.width + start
                y: root.vert ? progs.y + progs.height + start : (parent.height - height) / 2
                width: root.vert ? 20 : Math.max(0, clk.x - 24 - x)
                height: root.vert ? Math.max(0, clk.y - 24 - y) : 20
                visible: (root.vert ? height : width) > 90
                clip: true

                Lb {
                    x: (parent.width - width) / 2
                    y: (parent.height - height) / 2
                    width: root.vert ? parent.height : parent.width
                    rotation: root.vert ? 90 : 0
                    elide: Text.ElideRight
                    text: root.activeWindowTitle
                    color: colours.grey
                    px: 11
                }
            }

            Pile {
                id: clk

                objectName: "menu:clock"
                anchors.centerIn: parent

                TapHandler { onTapped: root.toggle("notifications") }
                HoverHandler { cursorShape: Qt.PointingHandCursor }

                Item {
                    visible: root.vert && !root.clock24
                    width: 34
                    height: 24

                    Rectangle {
                        width: parent.width
                        height: 16
                        radius: 8
                        color: colours.s2
                        Lb { anchors.centerIn: parent; text: Qt.formatTime(root.now, "AP"); color: colours.fg; px: 10 }
                    }
                }
                Num { text: root.vert ? Theme.hh(root.now).padStart(2, "0") : Theme.hh(root.now); color: colours.fg; font.pixelSize: 30 }
                Num { visible: !root.vert; text: ":"; color: colours.fg; font.pixelSize: 30 }
                Num { text: Qt.formatTime(root.now, "mm"); color: colours.fg; font.pixelSize: 30 }
                Num { visible: !root.vert && root.seconds; text: ":"; color: colours.grey; font.pixelSize: 30 }
                Num { visible: root.seconds; text: Qt.formatTime(root.now, "ss"); color: colours.grey; font.pixelSize: 30 }
                Lb { visible: !root.vert && !root.clock24; leftPadding: 8; text: Qt.formatTime(root.now, "AP"); color: colours.fg; px: 10 }
                Lb {
                    topPadding: root.vert ? 8 : 0
                    leftPadding: root.vert ? 0 : 12
                    width: root.vert ? pill.width - 8 : undefined
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: root.vert ? Text.WordWrap : Text.NoWrap
                    text: Qt.locale(String(root.services?.i18n?.locale || "en_US")).toString(root.now, "ddd d").replace(".", "")
                    color: colours.grey
                    px: 10
                }
            }

            Pile {
                x: root.vert ? (parent.width - width) / 2 : parent.width - width - 22
                y: root.vert ? parent.height - height - 22 : (parent.height - height) / 2
                spacing: 20

                Repeater {
                    model: root.signs

                    Loader {
                        id: sign

                        required property string modelData

                        objectName: root.menus[sign.modelData] ? `menu:${root.menus[sign.modelData]}` : ""
                        active: !root.hidden[sign.modelData]
                        visible: active
                        sourceComponent: root.pictures[sign.modelData]

                        TapHandler {
                            margin: 10
                            onTapped: {
                                root.hideTip();
                                const press = root.presses[sign.modelData];
                                if (press)
                                    press(sign);
                            }
                        }
                        HoverHandler {
                            margin: 10
                            cursorShape: Qt.PointingHandCursor
                            onHoveredChanged: {
                                if (hovered) {
                                    root.tipAt = sign.mapToItem(pill, sign.width / 2, sign.height / 2);
                                    root.under = sign.modelData;
                                } else if (root.under === sign.modelData)
                                    root.under = "";
                                const slot = root.opens[sign.modelData];
                                if (slot)
                                    root.bus.emit("slot.soon", root.screenNameKey, { slot: slot, soon: hovered });
                                if (hovered && (sign.modelData === "battery" || sign.modelData === "mode") && !pop.visible)
                                    root.popAt = sign.mapToItem(pill, sign.width, sign.height);
                            }
                        }
                    }
                }
            }
        }
    }

    component Sign: Icon {
        required property string part
        property bool lit: false
        color: lit || root.under === part ? colours.fg : colours.grey
    }

    Component { id: widgetsC; Sign { part: "widgets"; text: "\u{F072C}" } }
    Component { id: ejectC; Sign { part: "eject"; text: "\u{F01EA}" } }
    Component { id: powerC; Sign { part: "power"; text: "\u{F0425}" } }
    Component { id: layoutC; Lb { text: root.services.layouts.active?.mark ?? ""; color: root.under === "layout" ? colours.fg : colours.grey; px: 10 } }
    Component {
        id: notesC
        Sign {
            part: "notes"
            text: root.services?.notifications?.dnd ? "\u{F009B}" : "\u{F009A}"
            lit: Number(root.services?.notifications?.count ?? 0) > 0
        }
    }
    Component {
        id: bluetoothC
        Sign {
            part: "bluetooth"
            text: root.services.bluetooth.enabled ? "\u{F00AF}" : "\u{F00B2}"
            lit: root.services.bluetooth.connectedCount > 0
        }
    }
    Component {
        id: soundC
        Icon {
            text: root.audioMuted ? "\u{F075F}" : "\u{F057E}"
            color: colours.fg
            Notch { anchors.margins: -10; onNotch: d => root.services.audio.setVolume(root.services.audio.volume + d * 0.05) }
            TapHandler { acceptedButtons: Qt.MiddleButton; onTapped: root.services.audio.toggleMute() }
        }
    }
    Component {
        id: recordC
        Pile {
            spacing: 6
            Item {
                width: 12
                height: 12
                Rectangle { anchors.fill: parent; radius: root.under === "record" ? 2 : 6; color: colours.danger }
            }
            Lb {
                readonly property var marks: root.services.capture.marks
                visible: !root.vert && text !== ""
                text: marks.length > 1 ? String(marks.length) : marks[0]?.time || marks[0]?.name || ""
                color: colours.fg
                px: 10
            }
        }
    }
    Component {
        id: awakeC
        Item {
            implicitWidth: awake.width
            implicitHeight: awake.height

            Pile {
                id: awake

                spacing: 4
                Sign { part: "awake"; text: "\u{F0176}"; lit: true }
                Lb { visible: text !== ""; text: root.services.power.awakeLeft; color: colours.fg; px: 10 }
            }
            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                onClicked: mouse => mouse.button === Qt.RightButton ? root.services.session.openSettings("power") : root.services.power.keepAwake(-1)
            }
        }
    }
    Component {
        id: focusC
        Pile {
            spacing: 4
            Sign { part: "focus"; text: root.services.notifications.onBreak ? "\u{F03E4}" : "\u{F051B}"; lit: true }
            Lb { text: root.services.notifications.focusText; color: colours.fg; px: 10 }
        }
    }
    Component {
        id: clipboardC
        Sign {
            id: clipSign

            part: "clipboard"
            text: "\u{F014C}"
            opacity: root.services.clipboard.paused ? 0.5 : 1
            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                onClicked: mouse => root.openClipboard(clipSign, mouse.button === Qt.RightButton)
            }
        }
    }
    Component {
        id: networkC
        Item {
            id: net

            readonly property color ink: root.netConnected ? colours.fg : colours.grey
            readonly property string other: ({ airplane: "\u{F001D}", network_off: "\u{F0319}", network_limited: "\u{F0A8D}", ethernet: "\u{F0200}" })[root.netGlyph] ?? ""
            width: 20
            height: 18

            Icon { visible: net.other !== ""; anchors.centerIn: parent; text: net.other; color: net.ink }
            Shape {
                anchors.fill: parent
                visible: net.other === ""
                ShapePath {
                    strokeColor: net.ink; strokeWidth: 2.2; capStyle: ShapePath.RoundCap; fillColor: "transparent"
                    PathAngleArc { centerX: 10; centerY: 15; radiusX: 5.5; radiusY: 5.5; startAngle: 220; sweepAngle: 100 }
                }
                ShapePath {
                    strokeColor: root.netConnected && !root.netStrong ? colours.mute : net.ink; strokeWidth: 2.2; capStyle: ShapePath.RoundCap; fillColor: "transparent"
                    PathAngleArc { centerX: 10; centerY: 15; radiusX: 10.5; radiusY: 10.5; startAngle: 220; sweepAngle: 100 }
                }
                ShapePath {
                    strokeColor: root.wifiEnabled ? "transparent" : net.ink; strokeWidth: 2.2; capStyle: ShapePath.RoundCap
                    startX: 3; startY: 2
                    PathLine { x: 17; y: 17 }
                }
                ShapePath {
                    strokeWidth: -1; fillColor: net.ink
                    PathAngleArc { centerX: 10; centerY: 15; radiusX: 1.9; radiusY: 1.9; startAngle: 0; sweepAngle: 360 }
                }
            }
        }
    }
    Component {
        id: batteryC
        Item {
            width: cell.width
            height: cell.height

            Pile {
                id: cell

                spacing: 8
                Icon { visible: root.batteryCharging; text: "\u{F140B}"; color: colours.fg; font.pixelSize: 14 }
                Rectangle { visible: root.backup; width: 9; height: 9; radius: 4.5; color: colours.danger }
                Rectangle {
                    visible: !root.backup
                    width: root.vert ? 14 : 26
                    height: root.vert ? 26 : 14
                    radius: 7
                    color: "transparent"
                    border { width: 1.5; color: colours.grey }

                    Rectangle {
                        x: 3
                        y: parent.height - 3 - height
                        width: root.vert ? parent.width - 6 : (parent.width - 6) * root.charge
                        height: root.vert ? (parent.height - 6) * root.charge : parent.height - 6
                        radius: 4
                        color: root.batteryLow ? colours.danger : colours.fg
                    }
                }
                Lb {
                    width: Math.max(implicitWidth, full.implicitWidth)
                    horizontalAlignment: Text.AlignHCenter
                    text: root.backup ? root.reserve.shortText : Math.round(root.charge * 100)
                    color: root.backup ? colours.fg : colours.grey
                    px: 10
                }
                Lb { id: full; visible: false; text: "100"; px: 10 }
            }
            Notch { anchors.margins: -10; onNotch: d => root.services.brightness.turn(root.screenNameKey, d) }
        }
    }
    Component {
        id: modeC
        Item {
            width: 40
            height: 22

            Row {
                anchors.centerIn: parent
                spacing: 2

                Repeater {
                    model: root.modes.length

                    Rectangle {
                        required property int index
                        anchors.bottom: parent.bottom
                        width: 3
                        height: 5 + index * 3
                        radius: 1.5
                        color: index <= root.mode ? colours.fg : colours.s3
                    }
                }
            }
        }
    }

    // qmllint disable uncreatable-type
    PopupWindow {
        // qmllint enable uncreatable-type
        visible: root.tipText !== ""
        color: "transparent"
        implicitWidth: Math.ceil(tipCard.width * stage.s)
        implicitHeight: Math.ceil(tipCard.height * stage.s)
        mask: Region {}
        anchor {
            // qmllint disable incompatible-type
            item: pill
            rect: root.vert ? Qt.rect(pill.width + 8, root.tipAt.y, 1, 1) : Qt.rect(root.tipAt.x, pill.height + 8, 1, 1)
            edges: Edges.Top | Edges.Left
            gravity: root.vert ? Edges.Right : Edges.Bottom
            adjustment: PopupAdjustment.Slide
            // qmllint enable incompatible-type
        }

        Stage {
            screen: root.screen

            Rectangle {
                id: tipCard

                width: tipLabel.width + 28
                height: 34
                radius: Theme.corner(17)
                color: Theme.surf("bar")
                border { width: 1; color: Theme.rim("bar") }

                Lb {
                    id: tipLabel

                    anchors.centerIn: parent
                    width: Math.min(implicitWidth, 420)
                    elide: Text.ElideRight
                    text: root.tipText
                    color: Theme.fg
                    px: 11
                }
            }
        }
    }

    // qmllint disable uncreatable-type
    PopupWindow {
        // qmllint enable uncreatable-type
        id: windowsPop

        property real t: root.programOpen ? 1 : 0
        property var program: null
        Behavior on t { enabled: Theme.moving; NumberAnimation { duration: Theme.t; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.glide } }
        visible: t > 0
        onVisibleChanged: {
            if (!visible)
                root.programCard = false;
        }
        anchor {
            // qmllint disable incompatible-type
            item: pill
            rect: root.vert ? Qt.rect(pill.width + 14, root.programAt.y, 1, 1) : Qt.rect(root.programAt.x, pill.height + 14, 1, 1)
            edges: Edges.Top | Edges.Left
            gravity: root.vert ? Edges.Right : Edges.Bottom
            adjustment: PopupAdjustment.Slide
            // qmllint enable incompatible-type
        }
        implicitWidth: Math.ceil(windowsCard.implicitWidth * stage.s) || 1
        implicitHeight: Math.ceil(windowsCard.implicitHeight * stage.s) || 1
        color: "transparent"

        Connections {
            target: root

            function onProgramOpenChanged(): void {
                if (root.programOpen)
                    windowsPop.program = root.programOpen;
                else
                    root.programShown = "";
            }
        }

        Stage {
            screen: root.screen

            Loader {
                id: windowsCard

                active: windowsPop.visible
                sourceComponent: Rectangle {
                    implicitWidth: cards.width + 24
                    implicitHeight: cards.height + 24
                    radius: Theme.corner(36)
                    color: Theme.surf("bar")
                    border { width: 1; color: Theme.rim("bar") }
                    opacity: windowsPop.t
                    transform: Translate { x: root.vert ? -16 * (1 - windowsPop.t) : 0; y: root.vert ? 0 : -16 * (1 - windowsPop.t) }
                    HoverHandler { onHoveredChanged: root.programCard = hovered }
                    DragHold {
                        id: cardsHold

                        anchors.fill: parent
                        onContainsDragChanged: root.dragProgram(cardsHold)
                    }

                    Grid {
                        id: cards

                        readonly property var all: windowsPop.program?.windows ?? []

                        x: 12
                        y: 12
                        spacing: 8
                        columns: Math.max(1, Math.min(cards.all.length, Math.floor((stage.width - 160) / 258)))

                        Repeater {
                            model: ScriptModel { values: cards.all.map(w => w.address) }

                            TaskViewWindow {
                                id: card

                                required property string modelData

                                services: root.services
                                theme: cardTheme
                                toplevel: cards.all.find(w => w.address === card.modelData) ?? null
                                previewSize: Qt.size(248, 140)
                                selected: Boolean(card.toplevel?.activated)
                                onActivateRequested: {
                                    root.options.openWindow(card.toplevel);
                                    root.programShown = "";
                                }

                                DragHold {
                                    id: cardHold

                                    anchors.fill: parent
                                    onContainsDragChanged: root.dragProgram(cardHold)
                                    onHeld: {
                                        root.options.bringWindow(card.toplevel);
                                        root.programShown = "";
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    GlyphTheme {
        id: cardTheme

        tokens: root.tokens
        services: root.services
    }

    property point popAt
    property bool popHovered: false
    readonly property bool powHot: root.popHovered || root.under === "mode" || root.under === "battery" && !root.backup
    property bool powOpen: false
    property int powPeek: -1
    onPowHotChanged: root.powHot ? powOpenT.restart() : powCloseT.restart()

    Timer { id: powOpenT; interval: 180; onTriggered: if (root.powHot) root.powOpen = true }
    Timer { id: powCloseT; interval: 300; onTriggered: if (!root.powHot) root.powOpen = false }

    readonly property string batteryState: {
        if (root.batteryCharging)
            return root.charge < 1 ? root.tr("Charging") : root.tr("Fully charged");
        const minutes = Math.round(Number(root.services?.power?.secondsLeft ?? 0) / 60);
        return minutes > 0 ? `${root.tr("On battery")} · ${root.services.power.shortTime(minutes)}` : root.tr("On battery");
    }

    // qmllint disable uncreatable-type
    PopupWindow {
        // qmllint enable uncreatable-type
        id: pop

        property real t: root.powOpen ? 1 : 0
        Behavior on t { NumberAnimation { duration: Theme.t; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.glide } }
        visible: t > 0
        onVisibleChanged: {
            if (!visible) {
                root.popHovered = false;
                root.powPeek = -1;
            }
        }
        anchor {
            // qmllint disable incompatible-type
            item: pill
            rect: root.vert ? Qt.rect(pill.width + 14, root.popAt.y, 1, 1) : Qt.rect(root.popAt.x, pill.height + 14, 1, 1)
            edges: Edges.Top | Edges.Left
            gravity: root.vert ? Edges.Top | Edges.Right : Edges.Bottom | Edges.Left
            // qmllint enable incompatible-type
        }
        implicitWidth: Math.ceil(440 * stage.s)
        implicitHeight: Math.ceil(popCard.implicitHeight * stage.s) || 1
        color: "transparent"

        Stage {
            screen: root.screen

            Loader {
                id: popCard

                active: pop.visible
                sourceComponent: Rectangle {
                    width: 440
                    implicitHeight: body.height + 52
                    radius: Theme.corner(36)
                    color: Theme.surf("bar")
                    border { width: 1; color: Theme.rim("bar") }
                    opacity: pop.t
                    transform: Translate { x: root.vert ? -16 * (1 - pop.t) : 0; y: root.vert ? 0 : -16 * (1 - pop.t) }
                    HoverHandler { onHoveredChanged: root.popHovered = hovered }

                    Column {
                        id: body

                        x: 26
                        y: 26
                        width: parent.width - 52
                        spacing: 18

                        Row {
                            visible: root.hasBattery
                            spacing: 14
                            Num { text: Math.round(root.charge * 100); font.pixelSize: 72 }
                            Column {
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 6
                                Lb { text: `% ${root.tr("Battery")}`; color: Theme.fg }
                                Lb { text: root.batteryState }
                                Lb { visible: root.under !== "mode" && root.services.brightness.canSet(root.screenNameKey); text: root.tr("Wheel: brightness") }
                            }
                        }
                        Seg { visible: root.hasBattery; width: parent.width; height: 6; n: 24; f: root.charge; on: root.batteryLow ? Theme.red : Theme.fg }

                        Lb { topPadding: root.hasBattery ? 6 : 0; text: root.tr("Power mode") }
                        Row {
                            spacing: (body.width - root.modes.length * 80) / Math.max(1, root.modes.length - 1)

                            Repeater {
                                model: root.modes

                                Column {
                                    id: mo

                                    required property var modelData
                                    required property int index
                                    readonly property bool on: root.mode === index
                                    spacing: 10

                                    Rectangle {
                                        width: 80
                                        height: 80
                                        radius: 40
                                        color: mo.on ? Theme.fg : moHov.hovered ? Theme.s3 : Theme.tile("bar")
                                        Behavior on color { ColorAnimation { duration: Theme.t } }

                                        Row {
                                            anchors.centerIn: parent
                                            spacing: 4

                                            Repeater {
                                                model: root.modes.length

                                                Rectangle {
                                                    required property int index
                                                    anchors.bottom: parent.bottom
                                                    width: 5
                                                    height: 8 + index * 6
                                                    radius: 2.5
                                                    color: index <= mo.index ? (mo.on ? Theme.ink : Theme.fg) : (mo.on ? Theme.mute : Theme.s3)
                                                }
                                            }
                                        }
                                        HoverHandler {
                                            id: moHov

                                            cursorShape: Qt.PointingHandCursor
                                            onHoveredChanged: {
                                                if (hovered)
                                                    root.powPeek = mo.index;
                                                else if (root.powPeek === mo.index)
                                                    root.powPeek = -1;
                                            }
                                        }
                                        TapHandler { onTapped: root.setMode(mo.index) }
                                    }
                                    Lb { anchors.horizontalCenter: parent.horizontalCenter; text: mo.modelData.name; color: mo.on ? Theme.fg : Theme.grey }
                                }
                            }
                        }
                        Lb {
                            width: parent.width
                            elide: Text.ElideRight
                            text: root.modes[root.powPeek >= 0 ? root.powPeek : root.mode].what
                        }
                    }
                }
            }
        }
    }
}
