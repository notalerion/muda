// SPDX-License-Identifier: GPL-3.0-or-later
// Nothing/Glyph quick settings drawer:
// visual design adapted from glyph-rice quick/Quick.qml and quick/Picker.qml (GPL-3.0),
// rewritten for muda tokens, services, bus, responsive geometry, and zero idle wakeups.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import "../../../styles/nothing"

// qmllint disable uncreatable-type
PanelWindow {
    // qmllint enable uncreatable-type
    id: root

    required property var tokens
    required property var services
    required property var bus
    property bool committed: false

    // Set by Surface.qml
    property bool open: false
    // Expanded inline picker: "" | "wifi" | "bt"
    property string pickerKind: ""
    property string pendingWifiSsid: ""
    property real brightnessValue: 1.0

    readonly property bool surfaceReady: true
    readonly property bool mustMap: false
    readonly property string surfaceNamespace: WlrLayershell.namespace
    readonly property int reportedExclusiveZone: 0

    readonly property string screenNameKey: root.screen ? root.screen.name : ""

    readonly property int targetWidth: Math.max(320, Number(root.tokens?.width ?? 456))
    readonly property int cornerRadius: Math.max(18, Number(root.tokens?.radius ?? 32))
    readonly property int topClearance: Math.max(34, Number(root.tokens?.offset ?? 38))
    readonly property bool anchorBottom: Boolean(root.tokens?.anchorBottom ?? false)

    readonly property int panelWidth: Math.max(300, Math.min(root.targetWidth, Math.max(300, root.width - 28)))
    readonly property int maxPanelHeight: Math.max(280, root.height - root.topClearance - 16)

    readonly property date clockDate: root.services?.clock?.date ?? new Date()
    readonly property string localeName: String(root.services?.i18n?.locale || "en_US")
    readonly property string timeDisplay: String(root.services?.clock?.timeText || Qt.formatTime(root.clockDate, "HH:mm"))
    readonly property string dateDisplay: Qt.locale(root.localeName).toString(root.clockDate, "ddd d MMM")

    readonly property bool wifiEnabled: root.services?.network?.wifiEnabled !== false
    readonly property bool netConnected: Boolean(root.services?.network?.connected)
    readonly property bool wifiThere: !["service", "adapter"].includes(root.services?.network?.wifiProblem)
    readonly property string netType: String(root.services?.network?.type ?? "wifi")
    readonly property string netSsid: String(root.services?.network?.ssid ?? "")
    readonly property bool wifiScanning: Boolean(root.services?.network?.scanning)
    readonly property string wifiConnectError: String(root.services?.network?.connectError ?? "")
    readonly property string wifiConnectErrorSsid: String(root.services?.network?.connectErrorSsid ?? "")
    readonly property string pendingWifiError: (root.pendingWifiSsid !== "" && root.wifiConnectErrorSsid === root.pendingWifiSsid)
        ? root.wifiConnectError
        : ""
    readonly property bool pendingWifiNowActive: {
        if (root.pendingWifiSsid === "")
            return false;
        if (root.netConnected && root.netSsid === root.pendingWifiSsid)
            return true;
        for (let i = 0; i < root.wifiRows.length; i++) {
            if (root.wifiRows[i].ssid === root.pendingWifiSsid && root.wifiRows[i].active)
                return true;
        }
        return false;
    }

    // What the pill is about: Wi-Fi, even while a cable is used
    readonly property string wifiSubtitle: {
        const net = root.services?.network;
        if (net?.wifiProblem === "service" || net?.wifiProblem === "adapter")
            return root.tr("unavailable");
        if (!root.wifiEnabled)
            return net?.airplane ? root.tr("airplane mode") : root.tr("off");
        if (net?.connectingSsid)
            return root.tr("connecting");
        if (root.netSsid !== "")
            return root.netType === "wifi" && net?.online === false ? root.tr("no internet") : root.netSsid;
        return root.netType === "ethernet" && root.netConnected ? root.tr("cable in use") : root.tr("not connected");
    }

    readonly property bool btAvailable: Boolean(root.services?.bluetooth?.available)
    readonly property bool btEnabled: Boolean(root.services?.bluetooth?.enabled)
    readonly property int btConnectedCount: Math.max(0, Number(root.services?.bluetooth?.connectedCount ?? 0))
    readonly property bool btDiscovering: Boolean(root.services?.bluetooth?.discovering)

    readonly property string btSubtitle: {
        if (!root.btAvailable)
            return root.tr("unavailable");
        if (!root.btEnabled)
            return root.tr("off");
        if (root.btConnectedCount > 0) {
            const list = root.btRows;
            for (let i = 0; i < list.length; i++) {
                if (list[i].connected && list[i].name !== "")
                    return list[i].name;
            }
            return `${root.btConnectedCount} ${root.tr("connected")}`;
        }
        return root.tr("on");
    }

    readonly property var wifiRows: {
        if (!root.visible || root.pickerKind !== "wifi" || !root.wifiEnabled)
            return [];
        const raw = root.services?.network?.networks;
        const out = [];
        const seen = ({});
        if (raw && typeof raw.length === "number") {
            for (let i = 0; i < raw.length; i++) {
                const n = raw[i];
                if (!n)
                    continue;
                const ssid = String(n.ssid ?? "").trim();
                if (ssid === "" || seen[ssid])
                    continue;
                seen[ssid] = true;
                out.push({
                    id: String(n.bssid && String(n.bssid) !== "" ? n.bssid : ssid),
                    ssid: ssid,
                    strength: Math.max(0, Math.min(100, Math.round(Number(n.strength ?? 0)))),
                    active: Boolean(n.active),
                    connecting: Boolean(n.connecting),
                    known: Boolean(n.known),
                    enterprise: Boolean(n.enterprise),
                    secured: Boolean(n.secured)
                });
            }
        }
        out.sort((a, b) => (Number(b.active) - Number(a.active)) || (b.strength - a.strength) || a.ssid.localeCompare(b.ssid));
        return out.slice(0, 8);
    }

    readonly property var btRows: {
        if (!root.visible)
            return [];
        const raw = root.services?.bluetooth?.devices;
        const out = [];
        if (raw && typeof raw.length === "number") {
            for (let i = 0; i < raw.length; i++) {
                const d = raw[i];
                if (!d)
                    continue;
                const did = String(d.id ?? i);
                const dname = String(d.name ?? "").trim();
                if (dname === "" && !d.paired && !d.connected)
                    continue;
                out.push({
                    id: did,
                    name: dname !== "" ? dname : did,
                    connected: Boolean(d.connected),
                    paired: Boolean(d.paired),
                    connecting: Boolean(d.connecting),
                    icon: String(d.icon ?? ""),
                    battery: Number(d.battery ?? -1)
                });
            }
        }
        out.sort((a, b) => (Number(b.connected) - Number(a.connected)) || (Number(b.paired) - Number(a.paired)) || a.name.localeCompare(b.name));
        return out.slice(0, 8);
    }

    readonly property bool dndEnabled: Boolean(root.services?.notifications?.dnd)
    readonly property bool idleInhibit: Boolean(root.services?.system?.idleInhibit)
    readonly property bool gameMode: Boolean(root.services?.system?.gameMode)
    readonly property bool audioMuted: Boolean(root.services?.audio?.muted)
    readonly property real audioVolume: Math.max(0, Number(root.services?.audio?.volume ?? 0.5))
    readonly property bool micMuted: Boolean(root.services?.audio?.micMuted)

    readonly property string powerProfile: String(root.services?.power?.profile ?? "balanced")
    readonly property int powerProfileIndex: root.powerProfile === "performance"
        ? 2
        : (root.powerProfile === "power-saver" ? 0 : 1)
    readonly property var powerModes: [
        { id: "power-saver", label: root.tr("saver") },
        { id: "balanced", label: root.tr("bal") },
        { id: "performance", label: root.tr("perf") }
    ]

    readonly property bool mediaPlaying: Boolean(root.services?.media?.playing)
    readonly property string mediaTitle: String(root.services?.media?.title ?? "").trim()
    readonly property string mediaArtist: String(root.services?.media?.artist ?? "").trim()
    readonly property string mediaArtUrl: String(root.services?.media?.artUrl ?? "").trim()
    readonly property bool hasMedia: root.mediaPlaying || root.mediaTitle !== ""

    function tr(text: string): string {
        return root.services?.i18n ? root.services.i18n.tr(text) : text;
    }

    function deviceGlyph(kind: string): string {
        const known = [["head", "speaker"], ["audio", "speaker"], ["phone", "phone"], ["keyboard", "keyboard"], ["mouse", "mouse"], ["gaming", "games"]];
        return known.find(k => kind.includes(k[0]))?.[1] ?? (kind === "" ? "bluetooth" : "devices_other");
    }

    function closeDrawer(): void {
        root.bus.close("quickSettings", root.screenNameKey);
    }

    function syncBrightness(): void {
        if (root.services?.brightness && typeof root.services.brightness.levelFor === "function")
            root.brightnessValue = Math.max(0, Math.min(1, Number(root.services.brightness.levelFor(root.screenNameKey) ?? 1.0)));
    }

    property string watched: ""

    // Lists are kept fresh only while they are on the screen
    function syncWatch(): void {
        const wanted = root.visible ? root.pickerKind : "";
        if (wanted === root.watched)
            return;
        const service = kind => kind === "wifi" ? root.services?.network : root.services?.bluetooth;
        if (root.watched !== "")
            service(root.watched)?.watch(false);
        root.watched = wanted;
        if (wanted !== "") {
            service(wanted)?.clearError();
            service(wanted)?.watch(true);
        }
    }

    function togglePicker(kind: string): void {
        if (root.pickerKind === kind) {
            root.pickerKind = "";
            root.pendingWifiSsid = "";
        } else {
            root.pickerKind = kind;
            root.pendingWifiSsid = "";
        }
        root.syncWatch();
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

    visible: root.committed && (root.open || motion.running)
    onOpenChanged: root.move()
    onCommittedChanged: root.move()
    color: "transparent"

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    WlrLayershell.namespace: "muda-proto-quickSettings-nothing"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.exclusionMode: ExclusionMode.Ignore
    WlrLayershell.keyboardFocus: root.visible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    Component.onCompleted: {
        root.move();
        root.syncBrightness();
    }

    Component.onDestruction: {
        root.pickerKind = "";
        root.syncWatch();
    }

    onVisibleChanged: {
        if (root.visible) {
            root.syncBrightness();
            drawerScope.forceActiveFocus();
        } else {
            root.pickerKind = "";
            root.pendingWifiSsid = "";
            bodyFlick.contentY = 0;
        }
        root.syncWatch();
    }

    onPendingWifiSsidChanged: {
        wifiPwInput.clear();
        if (root.pendingWifiSsid !== "" && root.visible && root.pickerKind === "wifi")
            Qt.callLater(() => wifiPwInput.forceActiveFocus());
    }

    onWifiConnectErrorSsidChanged: {
        if (root.visible && root.pickerKind === "wifi" && root.services.network.connectErrorKind === "password")
            root.pendingWifiSsid = root.wifiConnectErrorSsid;
    }

    onPendingWifiNowActiveChanged: {
        if (root.pendingWifiNowActive) {
            root.pendingWifiSsid = "";
            if (root.visible)
                drawerScope.forceActiveFocus();
        }
    }

    GlyphPalette {
        id: pal

        tokens: root.tokens
    }

    GlyphFonts {
        id: fonts
    }

    Connections {
        target: root.services?.brightness ?? null

        function onLevelChanged(screenName: string): void {
            if (screenName === "" || screenName === root.screenNameKey)
                root.syncBrightness();
        }
    }

    // Short and straight, see styles/nothing/Motion
    PanelMotion {
        id: motion
    }

    function move(): void {
        Motion.services = root.services;
        if (root.open && root.committed)
            motion.open();
        else
            motion.close();
    }

    FocusScope {
        id: drawerScope

        opacity: motion.fade
        enabled: root.open

        anchors.fill: parent
        focus: root.visible

        Keys.onEscapePressed: {
            if (root.pendingWifiSsid !== "") {
                root.pendingWifiSsid = "";
                drawerScope.forceActiveFocus();
            } else if (root.pickerKind !== "") {
                root.pickerKind = "";
                root.syncWatch();
            } else {
                root.closeDrawer();
            }
        }

        // Backdrop scrim; clicking outside panel closes quick settings
        Rectangle {
            anchors.fill: parent
            color: pal.fade(pal.bg, pal.light ? 0.28 : 0.40)

            MouseArea {
                anchors.fill: parent
                onClicked: root.closeDrawer()
            }
        }

        Rectangle {
            id: panelCard

            readonly property int pad: 20
            readonly property int innerW: width - pad * 2
            readonly property int maxBodyH: Math.max(120, root.maxPanelHeight - pad * 2 - headerRow.height - 16)
            readonly property int bodyH: Math.min(maxBodyH, bodyColumn.implicitHeight)

            x: Math.max(14, root.width - width - 14)
            y: root.anchorBottom
                ? Math.max(root.topClearance, root.height - height - 14)
                : root.topClearance
            width: root.panelWidth
            height: pad * 2 + headerRow.height + 16 + bodyH
            radius: root.cornerRadius
            color: pal.s1
            border {
                width: 1
                color: pal.s3
            }

            MouseArea {
                anchors.fill: parent
            }

            // 1. Pinned header: Doto clock + date on left, screenshot / lock / power round buttons on right
            Item {
                id: headerRow

                x: panelCard.pad
                y: panelCard.pad
                width: panelCard.innerW
                height: 44

                Row {
                    anchors {
                        left: parent.left
                        verticalCenter: parent.verticalCenter
                    }
                    spacing: 12

                    GlyphNum {
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.timeDisplay
                        px: 36
                        color: pal.fg
                    }

                    GlyphLabel {
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.dateDisplay
                        px: 10
                        color: pal.grey
                    }
                }

                Row {
                    anchors {
                        right: parent.right
                        verticalCenter: parent.verticalCenter
                    }
                    spacing: 8

                    // Region screenshot button
                    Rectangle {
                        width: 36
                        height: 36
                        radius: 18
                        color: shotHover.containsMouse ? pal.s3 : pal.s2

                        Item {
                            anchors.centerIn: parent
                            width: 14
                            height: 12

                            Rectangle {
                                anchors.fill: parent
                                radius: 2
                                color: "transparent"
                                border {
                                    width: 1.5
                                    color: pal.fg
                                }
                            }

                            Rectangle {
                                anchors.centerIn: parent
                                width: 4
                                height: 4
                                radius: 2
                                color: pal.fg
                            }
                        }

                        MouseArea {
                            id: shotHover

                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                root.closeDrawer();
                                if (root.services?.capture && typeof root.services.capture.screenshot === "function")
                                    root.services.capture.screenshot("region");
                            }
                        }
                    }

                    // Lock session button
                    Rectangle {
                        width: 36
                        height: 36
                        radius: 18
                        color: lockHover.containsMouse ? pal.s3 : pal.s2

                        Item {
                            anchors.centerIn: parent
                            width: 12
                            height: 14

                            Rectangle {
                                anchors.horizontalCenter: parent.horizontalCenter
                                y: 0
                                width: 8
                                height: 7
                                radius: 4
                                color: "transparent"
                                border {
                                    width: 1.5
                                    color: pal.fg
                                }
                            }

                            Rectangle {
                                anchors.horizontalCenter: parent.horizontalCenter
                                y: 5
                                width: 11
                                height: 8
                                radius: 2
                                color: pal.fg
                            }
                        }

                        MouseArea {
                            id: lockHover

                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                root.closeDrawer();
                                if (root.services?.session && typeof root.services.session.lock === "function")
                                    root.services.session.lock();
                            }
                        }
                    }

                    // Power screen button
                    Rectangle {
                        width: 36
                        height: 36
                        radius: 18
                        color: pwrHover.containsMouse ? pal.s3 : pal.s2

                        Item {
                            anchors.centerIn: parent
                            width: 14
                            height: 14

                            Rectangle {
                                anchors.centerIn: parent
                                width: 12
                                height: 12
                                radius: 6
                                color: "transparent"
                                border {
                                    width: 1.5
                                    color: pal.fg
                                }
                            }

                            Rectangle {
                                anchors.horizontalCenter: parent.horizontalCenter
                                y: 0
                                width: 4
                                height: 4
                                color: pwrHover.containsMouse ? pal.s3 : pal.s2
                            }

                            Rectangle {
                                anchors.horizontalCenter: parent.horizontalCenter
                                y: 0
                                width: 1.5
                                height: 6
                                radius: 0.75
                                color: pal.fg
                            }
                        }

                        MouseArea {
                            id: pwrHover

                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.bus.open("power", root.screenNameKey)
                        }
                    }
                }
            }

            // Scrollable body
            Flickable {
                id: bodyFlick

                x: panelCard.pad
                y: headerRow.y + headerRow.height + 16
                width: panelCard.innerW
                height: panelCard.bodyH
                contentWidth: width
                contentHeight: bodyColumn.implicitHeight
                clip: contentHeight > height
                interactive: contentHeight > height
                boundsBehavior: Flickable.StopAtBounds

                Column {
                    id: bodyColumn

                    width: bodyFlick.width
                    spacing: 14

                    // 2. Connectivity pills: Wi-Fi & Bluetooth + expandable Picker
                    Row {
                        width: parent.width
                        spacing: 10

                        // Wi-Fi pill
                        ConnectivityPill {
                            width: Math.floor((parent.width - 10) / 2)
                            activeOn: root.wifiEnabled && root.wifiThere
                            expanded: root.pickerKind === "wifi"
                            titleText: root.tr("Wi-Fi")
                            subText: root.wifiSubtitle
                            isWifiIcon: true
                            onToggled: {
                                if (root.wifiThere && root.services?.network && typeof root.services.network.toggleWifi === "function")
                                    root.services.network.toggleWifi();
                            }
                            onExpandRequested: root.togglePicker("wifi")
                        }

                        // Bluetooth pill
                        ConnectivityPill {
                            width: parent.width - Math.floor((parent.width - 10) / 2) - 10
                            activeOn: root.btAvailable && root.btEnabled
                            expanded: root.pickerKind === "bt"
                            titleText: root.tr("Bluetooth")
                            subText: root.btSubtitle
                            isWifiIcon: false
                            onToggled: {
                                if (root.btAvailable && root.services?.bluetooth && typeof root.services.bluetooth.toggle === "function")
                                    root.services.bluetooth.toggle();
                            }
                            onExpandRequested: {
                                root.togglePicker("bt");
                            }
                        }
                    }

                    // Expandable inline Wi-Fi / Bluetooth picker card
                    Rectangle {
                        id: pickerBox

                        visible: root.pickerKind !== ""
                        width: parent.width
                        height: visible ? (pickerCol.implicitHeight + 24) : 0
                        radius: 22
                        color: pal.s2
                        border {
                            width: 1
                            color: pal.s3
                        }

                        Column {
                            id: pickerCol

                            x: 14
                            y: 12
                            width: parent.width - 28
                            spacing: 6

                            // Picker header row
                            Item {
                                width: parent.width
                                height: 22

                                GlyphLabel {
                                    anchors {
                                        left: parent.left
                                        verticalCenter: parent.verticalCenter
                                    }
                                    text: root.pickerKind === "wifi"
                                        ? (!root.wifiEnabled
                                            ? `${root.tr("wi-fi")} · ${root.tr("off")}`
                                            : `${root.tr("networks")} · ${root.wifiScanning ? root.tr("scanning") : root.wifiRows.length}`)
                                        : (!root.btEnabled
                                            ? `${root.tr("bluetooth")} · ${root.tr("off")}`
                                            : `${root.tr("devices")} · ${root.btRows.length}`)
                                    px: 10
                                    color: pal.grey
                                }

                                GlyphLabel {
                                    visible: root.pickerKind === "wifi" && root.wifiEnabled
                                    anchors {
                                        right: parent.right
                                        verticalCenter: parent.verticalCenter
                                    }
                                    text: root.pendingWifiSsid !== "" ? root.tr("cancel") : root.tr("rescan")
                                    px: 10
                                    color: pal.fg

                                    MouseArea {
                                        anchors { fill: parent; margins: -4 }
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            if (root.pendingWifiSsid !== "") {
                                                root.pendingWifiSsid = "";
                                                drawerScope.forceActiveFocus();
                                            } else if (root.services?.network && typeof root.services.network.rescan === "function") {
                                                root.services.network.rescan();
                                            }
                                        }
                                    }
                                }
                            }

                            // Wi-Fi rows
                            Repeater {
                                model: ScriptModel {
                                    objectProp: "id"
                                    values: root.pickerKind === "wifi" ? root.wifiRows : []
                                }

                                Rectangle {
                                    id: wifiRow

                                    required property var modelData

                                    width: pickerCol.width
                                    height: 44
                                    radius: 16
                                    color: wifiRowHover.containsMouse ? pal.s3 : "transparent"

                                    Rectangle {
                                        id: wifiBadge

                                        x: 6
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: 32
                                        height: 32
                                        radius: 16
                                        color: wifiRow.modelData.active ? pal.fg : pal.s3

                                        // 3-tier dot signal bar
                                        Row {
                                            anchors.centerIn: parent
                                            spacing: 2

                                            Repeater {
                                                model: 3

                                                Rectangle {
                                                    required property int index

                                                    anchors.bottom: parent.bottom
                                                    width: 2.5
                                                    height: 4 + index * 3
                                                    radius: 1.25
                                                    color: wifiRow.modelData.strength >= (index * 33 + 10)
                                                        ? (wifiRow.modelData.active ? pal.ink : pal.fg)
                                                        : pal.mute
                                                }
                                            }
                                        }
                                    }

                                    Column {
                                        anchors {
                                            left: wifiBadge.right
                                            leftMargin: 10
                                            right: parent.right
                                            rightMargin: 10
                                            verticalCenter: parent.verticalCenter
                                        }
                                        spacing: 1

                                        Text {
                                            width: parent.width
                                            textFormat: Text.PlainText
                                            elide: Text.ElideRight
                                            text: String(wifiRow.modelData.ssid ?? "")
                                            font {
                                                family: fonts.ui
                                                pixelSize: 13
                                                weight: Font.DemiBold
                                            }
                                            color: pal.fg
                                        }

                                        GlyphLabel {
                                            width: parent.width
                                            elide: Text.ElideRight
                                            text: `${wifiRow.modelData.connecting ? root.tr("connecting") : wifiRow.modelData.active ? root.tr("connected") : wifiRow.modelData.known ? root.tr("saved") : (wifiRow.modelData.secured ? root.tr("secured") : root.tr("open"))} · ${wifiRow.modelData.strength}%`
                                            px: 9
                                            color: pal.grey
                                        }
                                    }

                                    MouseArea {
                                        id: wifiRowHover

                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            const row = wifiRow.modelData;
                                            root.services.network.clearError();
                                            root.pendingWifiSsid = "";
                                            if (row.active)
                                                return;
                                            if (row.secured && !row.known && !row.enterprise)
                                                root.pendingWifiSsid = row.ssid;
                                            else
                                                root.services.network.connect(row.ssid, "");
                                        }
                                    }

                                    // On the row under the pointer, and always on the one in use
                                    Row {
                                        id: wifiActions

                                        anchors {
                                            right: parent.right
                                            rightMargin: 12
                                            verticalCenter: parent.verticalCenter
                                        }
                                        visible: wifiRow.modelData.active || wifiRow.modelData.known && (wifiRowHover.containsMouse || forgetWifi.hovered)
                                        spacing: 14

                                        TextAction {
                                            id: forgetWifi

                                            text: root.tr("forget")
                                            onTriggered: root.services.network.forget(wifiRow.modelData.ssid)
                                        }

                                        TextAction {
                                            visible: wifiRow.modelData.active
                                            text: root.tr("disconnect")
                                            onTriggered: root.services.network.disconnect()
                                        }
                                    }
                                }
                            }

                            // What went wrong when it is not about the password
                            GlyphLabel {
                                visible: root.pickerKind === "wifi" && text !== "" && root.pendingWifiSsid === ""
                                x: 12
                                width: pickerCol.width - 24
                                wrapMode: Text.Wrap
                                text: root.wifiConnectError
                                px: 9
                                color: pal.danger
                            }

                            Row {
                                visible: root.pickerKind === "wifi" && root.pendingWifiSsid === "" && (wifiFix.text !== "" || Boolean(root.services?.network?.portal))
                                x: 12
                                spacing: 14

                                TextAction {
                                    id: wifiFix

                                    visible: text !== ""
                                    text: root.tr(root.services?.network?.connectFix ?? "").toLowerCase()
                                    onTriggered: root.services.network.fixConnect()
                                }

                                TextAction {
                                    id: wifiPortal

                                    visible: Boolean(root.services?.network?.portal)
                                    text: root.tr("open sign-in page")
                                    onTriggered: root.services.network.openPortal()
                                }
                            }

                            GlyphLabel {
                                visible: root.pickerKind === "wifi" && text !== ""
                                x: 12
                                width: pickerCol.width - 24
                                wrapMode: Text.Wrap
                                text: root.services?.network?.repairText || (root.services?.network?.repaired ?? "")
                                px: 9
                                color: pal.grey
                            }

                            // Inline Wi-Fi password row + error message when credentials are required or rejected
                            Column {
                                visible: root.pickerKind === "wifi" && root.pendingWifiSsid !== ""
                                width: pickerCol.width
                                spacing: 4

                                Rectangle {
                                    width: parent.width
                                    height: 44
                                    radius: 22
                                    color: pal.s1
                                    border {
                                        width: 1
                                        color: root.pendingWifiError !== "" ? pal.danger : pal.s3
                                    }

                                    TextInput {
                                        id: wifiPwInput

                                        anchors {
                                            left: parent.left
                                            leftMargin: 16
                                            right: connectBtn.left
                                            rightMargin: 8
                                            verticalCenter: parent.verticalCenter
                                        }
                                        clip: true
                                        echoMode: TextInput.Password
                                        passwordCharacter: "•"
                                        color: pal.fg
                                        selectionColor: pal.s3
                                        selectedTextColor: pal.fg
                                        font {
                                            family: fonts.mono
                                            pixelSize: 13
                                        }
                                        cursorDelegate: Rectangle {
                                            width: 2
                                            color: pal.accent
                                            visible: wifiPwInput.activeFocus
                                        }
                                        onAccepted: {
                                            if (wifiPwInput.text.length >= 8) {
                                                const pw = wifiPwInput.text;
                                                wifiPwInput.clear();
                                                root.services.network.connect(root.pendingWifiSsid, pw);
                                            }
                                        }

                                        GlyphLabel {
                                            visible: wifiPwInput.text.length === 0
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: `${root.tr("password")} · ${root.pendingWifiSsid}`
                                            elide: Text.ElideRight
                                            width: parent.width
                                            px: 10
                                            color: pal.mute
                                        }
                                    }

                                    Rectangle {
                                        id: connectBtn

                                        anchors {
                                            right: parent.right
                                            rightMargin: 5
                                            verticalCenter: parent.verticalCenter
                                        }
                                        width: 34
                                        height: 34
                                        radius: 17
                                        color: wifiPwInput.text.length >= 8 ? pal.fg : pal.s3

                                        GlyphLabel {
                                            anchors.centerIn: parent
                                            text: "↵"
                                            px: 12
                                            color: wifiPwInput.text.length >= 8 ? pal.ink : pal.grey
                                        }

                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: wifiPwInput.accepted()
                                        }
                                    }
                                }

                                GlyphLabel {
                                    visible: root.pendingWifiError !== ""
                                    x: 12
                                    width: parent.width - 24
                                    elide: Text.ElideRight
                                    text: root.pendingWifiError
                                    wrapMode: Text.Wrap
                                    px: 9
                                    color: pal.danger
                                }
                            }

                            // Bluetooth rows
                            Repeater {
                                model: ScriptModel {
                                    objectProp: "id"
                                    values: root.pickerKind === "bt" ? root.btRows : []
                                }

                                Rectangle {
                                    id: btRow

                                    required property var modelData

                                    width: pickerCol.width
                                    height: 44
                                    radius: 16
                                    color: btRowHover.containsMouse ? pal.s3 : "transparent"

                                    Rectangle {
                                        id: btBadge

                                        x: 6
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: 32
                                        height: 32
                                        radius: 16
                                        color: btRow.modelData.connected ? pal.fg : pal.s3

                                        DotIcon {
                                            anchors.centerIn: parent
                                            size: 16
                                            name: root.deviceGlyph(btRow.modelData.icon)
                                            color: btRow.modelData.connected ? pal.ink : pal.fg
                                        }
                                    }

                                    Column {
                                        anchors {
                                            left: btBadge.right
                                            leftMargin: 10
                                            right: parent.right
                                            rightMargin: 10
                                            verticalCenter: parent.verticalCenter
                                        }
                                        spacing: 1

                                        Text {
                                            width: parent.width
                                            textFormat: Text.PlainText
                                            elide: Text.ElideRight
                                            text: String(btRow.modelData.name ?? "")
                                            font {
                                                family: fonts.ui
                                                pixelSize: 13
                                                weight: Font.DemiBold
                                            }
                                            color: pal.fg
                                        }

                                        GlyphLabel {
                                            width: parent.width
                                            elide: Text.ElideRight
                                            text: (btRow.modelData.connecting
                                                ? root.tr("connecting")
                                                : (btRow.modelData.connected
                                                    ? root.tr("connected")
                                                    : (btRow.modelData.paired ? root.tr("paired") : root.tr("pair"))))
                                                + (btRow.modelData.battery >= 0 ? ` · ${Math.round(btRow.modelData.battery * (btRow.modelData.battery <= 1 ? 100 : 1))}%` : "")
                                            px: 9
                                            color: pal.grey
                                        }
                                    }

                                    MouseArea {
                                        id: btRowHover

                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            if (root.services?.bluetooth && typeof root.services.bluetooth.toggleDevice === "function")
                                                root.services.bluetooth.toggleDevice(btRow.modelData.id);
                                        }
                                    }

                                    TextAction {
                                        id: forgetBt

                                        anchors {
                                            right: parent.right
                                            rightMargin: 12
                                            verticalCenter: parent.verticalCenter
                                        }
                                        visible: btRow.modelData.paired && (btRowHover.containsMouse || hovered)
                                        text: root.tr("remove")
                                        onTriggered: root.services.bluetooth.forget(btRow.modelData.id)
                                    }
                                }
                            }

                            // Pairing: the code, or the question
                            Column {
                                id: pairBox

                                readonly property var pairing: root.pickerKind === "bt" ? (root.services?.bluetooth?.pairing ?? null) : null
                                readonly property string step: String(pairing?.step ?? "")

                                visible: pairBox.pairing !== null
                                x: 6
                                width: pickerCol.width - 12
                                spacing: 8

                                GlyphLabel {
                                    width: parent.width
                                    wrapMode: Text.Wrap
                                    px: 10
                                    color: pal.grey
                                    text: `${pairBox.pairing?.name ?? ""} · ${({
                                            confirm: pairBox.pairing?.code ? root.tr("same code on the device?") : root.tr("allow it to connect?"),
                                            type: root.tr("type this on the device, then enter"),
                                            enter: root.tr("enter the code the device shows")
                                        })[pairBox.step] ?? root.tr("pairing")}`
                                }

                                GlyphNum {
                                    visible: text !== ""
                                    text: String(pairBox.pairing?.code ?? "")
                                    px: 34
                                    color: pal.fg
                                }

                                Rectangle {
                                    visible: pairBox.step === "enter"
                                    width: parent.width
                                    height: 36
                                    radius: 18
                                    color: pal.s1

                                    TextInput {
                                        id: pairCode

                                        anchors { fill: parent; leftMargin: 16; rightMargin: 16 }
                                        verticalAlignment: TextInput.AlignVCenter
                                        maximumLength: 16
                                        color: pal.fg
                                        font { family: fonts.mono; pixelSize: 13 }
                                        onVisibleChanged: if (visible) forceActiveFocus()
                                        onAccepted: {
                                            root.services.bluetooth.answerPairing(text);
                                            clear();
                                        }
                                    }
                                }

                                Row {
                                    spacing: 18

                                    TextAction {
                                        visible: pairBox.step === "confirm" || pairBox.step === "enter"
                                        text: pairBox.step === "enter" ? root.tr("ok") : root.tr("yes")
                                        onTriggered: pairBox.step === "enter" ? pairCode.accepted() : root.services.bluetooth.answerPairing(true)
                                    }

                                    TextAction {
                                        text: pairBox.step === "confirm" ? root.tr("no") : root.tr("cancel")
                                        onTriggered: root.services.bluetooth.answerPairing(false)
                                    }
                                }
                            }

                            GlyphLabel {
                                visible: root.pickerKind === "bt" && text !== ""
                                x: 12
                                width: pickerCol.width - 24
                                wrapMode: Text.Wrap
                                text: String(root.services?.bluetooth?.error ?? "")
                                px: 9
                                color: pal.danger
                            }

                            // Why the list is empty
                            GlyphLabel {
                                visible: root.pickerKind === "wifi" ? root.wifiRows.length === 0 : root.btRows.length === 0
                                width: pickerCol.width
                                wrapMode: Text.Wrap
                                text: root.pickerKind === "wifi"
                                    ? (root.services?.network?.wifiProblemText || (root.wifiScanning ? root.tr("looking for networks") : root.tr("no networks found")))
                                    : (root.services?.bluetooth?.problemText || (root.btDiscovering ? root.tr("looking for devices") : root.tr("no devices nearby")))
                                px: 10
                                color: pal.mute
                            }
                        }
                    }

                    // 3. Four circular Nothing quick tiles: DND, Caffeine, Mic, Dark
                    Row {
                        width: parent.width

                        QuickCircleTile {
                            width: Math.floor(parent.width / 4)
                            activeOn: root.dndEnabled
                            labelText: root.tr("dnd")
                            glyphKind: "dnd"
                            onTriggered: {
                                if (root.services?.notifications && typeof root.services.notifications.toggleDnd === "function")
                                    root.services.notifications.toggleDnd();
                            }
                        }

                        QuickCircleTile {
                            width: Math.floor(parent.width / 4)
                            activeOn: root.idleInhibit
                            labelText: root.idleInhibit && root.services?.power?.awakeLeft ? root.services.power.awakeLeft : root.tr("caffeine")
                            glyphKind: "caffeine"
                            onTriggered: {
                                if (root.services?.system && typeof root.services.system.toggleIdleInhibit === "function")
                                    root.services.system.toggleIdleInhibit();
                            }
                        }

                        QuickCircleTile {
                            width: Math.floor(parent.width / 4)
                            activeOn: !root.micMuted
                            labelText: root.tr("mic")
                            glyphKind: "mic"
                            onTriggered: {
                                if (root.services?.audio && typeof root.services.audio.toggleMicMute === "function")
                                    root.services.audio.toggleMicMute();
                            }
                        }

                        QuickCircleTile {
                            width: parent.width - 3 * Math.floor(parent.width / 4)
                            activeOn: !pal.light
                            labelText: root.tr("dark")
                            glyphKind: "dark"
                            onTriggered: {
                                if (root.services?.profile && typeof root.services.profile.setMode === "function")
                                    root.services.profile.setMode(pal.light ? "dark" : "light");
                            }
                        }
                    }

                    // The phone that is here, and sending to near devices
                    Row {
                        visible: Boolean(root.services?.near) && !root.services.near.shut
                        width: parent.width
                        spacing: 6

                        Repeater {
                            model: [
                                { what: "phone", text: root.services?.near?.phone ? `${root.services.near.phone.name}${root.services.near.phone.battery ? ` ${root.services.near.phone.battery.level}%` : ""}` : root.tr("phone"), lit: Boolean(root.services?.near?.phone) },
                                { what: "visible", text: (root.services?.near?.visible ?? "nobody") === "nobody" ? root.tr("not visible") : root.tr("visible"), lit: (root.services?.near?.visible ?? "nobody") !== "nobody" },
                                { what: "send", text: root.tr("send nearby"), lit: false }
                            ]

                            Rectangle {
                                id: nearChip

                                required property var modelData

                                width: (parent.width - 12) / 3
                                height: 36
                                radius: 18
                                color: nearChip.modelData.lit ? pal.fg : nearArea.containsMouse ? pal.s1 : pal.s2

                                GlyphLabel {
                                    anchors.centerIn: parent
                                    width: parent.width - 14
                                    horizontalAlignment: Text.AlignHCenter
                                    elide: Text.ElideRight
                                    text: nearChip.modelData.text.toLowerCase()
                                    px: 10
                                    color: nearChip.modelData.lit ? pal.ink : pal.fg
                                }

                                MouseArea {
                                    id: nearArea

                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        const near = root.services.near;
                                        if (nearChip.modelData.what === "visible")
                                            return near.setVisible(nearChip.modelData.lit ? "nobody" : "all");
                                        root.bus?.close("quickSettings", root.screenName);
                                        if (nearChip.modelData.what === "send")
                                            near.openSend([]);
                                        else
                                            near.open("phone");
                                    }
                                }
                            }
                        }
                    }

                    // The mode of the security, once one was chosen; a program that records now ends with a click
                    Row {
                        visible: Boolean(root.services?.security?.mode)
                        width: parent.width
                        spacing: 6

                        Repeater {
                            model: root.services?.security?.modes ?? []

                            Rectangle {
                                id: guardChip

                                required property var modelData
                                readonly property bool lit: guardChip.modelData.name === root.services.security.mode

                                width: (parent.width - 6 * (root.services.security.modes.length - 1)) / root.services.security.modes.length
                                height: 30
                                radius: 15
                                color: guardChip.lit ? (root.services.security.level === "amber" ? pal.danger : pal.fg) : guardArea.containsMouse ? pal.s1 : pal.s2
                                opacity: root.services.security.busy ? 0.6 : 1

                                GlyphLabel {
                                    anchors.centerIn: parent
                                    width: parent.width - 8
                                    horizontalAlignment: Text.AlignHCenter
                                    elide: Text.ElideRight
                                    text: guardChip.modelData.title.toLowerCase()
                                    px: 10
                                    color: guardChip.lit ? pal.ink : pal.fg
                                }

                                MouseArea {
                                    id: guardArea

                                    anchors.fill: parent
                                    enabled: !root.services.security.busy
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.services.security.setMode(guardChip.modelData.name)
                                }
                            }
                        }
                    }

                    GlyphLabel {
                        visible: text !== ""
                        width: parent.width
                        wrapMode: Text.Wrap
                        text: root.services?.security?.error || root.services?.security?.trouble || ""
                        px: 9
                        color: pal.danger
                    }

                    // While awake: for how long
                    Row {
                        visible: root.idleInhibit && Boolean(root.services?.power?.keepAwake)
                        width: parent.width
                        spacing: 6

                        Repeater {
                            model: [30, 60, 120, 240, 0]

                            Rectangle {
                                id: span

                                required property int modelData
                                readonly property bool lit: span.modelData === 0 && Boolean(root.services?.power?.awakeByHand) && !root.services.power.awakeUntil

                                width: (parent.width - 24) / 5
                                height: 30
                                radius: 15
                                color: span.lit ? pal.fg : spanArea.containsMouse ? pal.s1 : pal.s2

                                GlyphLabel {
                                    anchors.centerIn: parent
                                    text: span.modelData === 0 ? root.tr("always") : span.modelData === 30 ? "30m" : `${span.modelData / 60}h`
                                    px: 11
                                    color: span.lit ? pal.ink : pal.fg
                                }

                                MouseArea {
                                    id: spanArea

                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.services.power.keepAwake(span.modelData)
                                }
                            }
                        }
                    }

                    // 4. Dot-track pill sliders: Brightness & Volume
                    DotTrackSlider {
                        width: parent.width
                        value: root.brightnessValue
                        muted: false
                        isBrightness: true
                        onMoved: nextVal => {
                            root.brightnessValue = nextVal;
                            if (root.services?.brightness && typeof root.services.brightness.setLevel === "function")
                                root.services.brightness.setLevel(root.screenNameKey, nextVal);
                        }
                        onIconClicked: {}
                    }

                    DotTrackSlider {
                        width: parent.width
                        value: root.audioMuted ? 0 : root.audioVolume
                        muted: root.audioMuted
                        isBrightness: false
                        onMoved: nextVal => {
                            if (root.audioMuted && root.services?.audio && typeof root.services.audio.toggleMute === "function")
                                root.services.audio.toggleMute();
                            if (root.services?.audio && typeof root.services.audio.setVolume === "function")
                                root.services.audio.setVolume(nextVal);
                        }
                        onIconClicked: {
                            if (root.services?.audio && typeof root.services.audio.toggleMute === "function")
                                root.services.audio.toggleMute();
                        }
                    }

                    // The equaliser of the output in use. Click: on or off, at the right the next preset
                    Rectangle {
                        id: eqPill

                        readonly property var eq: root.services?.equaliser ?? null

                        function step(by: int): void {
                            const all = eqPill.eq.presets;
                            const now = all.findIndex(p => p.id === eqPill.eq.preset(eqPill.eq.current));
                            eqPill.eq.pick(eqPill.eq.current, all[((now < 0 ? 0 : now + by) + all.length) % all.length].id);
                        }

                        Component.onCompleted: eqPill.eq?.hold(true)
                        Component.onDestruction: eqPill.eq?.hold(false)
                        visible: Boolean(eqPill.eq?.available)
                        width: parent.width
                        height: 48
                        radius: 24
                        color: pal.s2

                        MouseArea {
                            anchors.fill: parent
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            cursorShape: Qt.PointingHandCursor
                            onClicked: mouse => {
                                if (mouse.button === Qt.RightButton)
                                    root.services.session.openSettings("audio");
                                else
                                    eqPill.eq.setOn(eqPill.eq.current, !eqPill.eq.on);
                            }
                            onWheel: wheel => eqPill.step(wheel.angleDelta.y > 0 ? -1 : 1)
                        }

                        GlyphLabel {
                            x: 20
                            anchors.verticalCenter: parent.verticalCenter
                            width: 110
                            elide: Text.ElideRight
                            text: eqPill.eq?.on ? eqPill.eq.presetName.toLowerCase() : root.tr("equaliser off")
                            px: 12
                            color: eqPill.eq?.on ? pal.fg : pal.mute
                        }

                        Loader {
                            x: 138
                            y: 4
                            width: parent.width - x - 52
                            height: parent.height - 8
                            active: Boolean(eqPill.eq?.available)
                            sourceComponent: eqPill.eq?.graph ?? null
                            onLoaded: {
                                const g = item as Item;
                                g.still = true;
                                g.dotted = true;
                                g.thickness = 2.5;
                                g.gains = Qt.binding(() => eqPill.eq?.gains(eqPill.eq.current) ?? []);
                                g.lit = Qt.binding(() => Boolean(eqPill.eq?.on));
                                g.accent = Qt.binding(() => pal.fg);
                            }
                        }

                        GlyphLabel {
                            anchors { right: parent.right; rightMargin: 20; verticalCenter: parent.verticalCenter }
                            text: ">"
                            px: 14
                            color: nextArea.containsMouse ? pal.fg : pal.grey

                            MouseArea {
                                id: nextArea

                                anchors { fill: parent; margins: -12 }
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: eqPill.step(1)
                            }
                        }
                    }

                    // 5. Power profile segmented pill + Game Mode circular button
                    Row {
                        width: parent.width
                        spacing: 10

                        Rectangle {
                            id: powerModePill

                            readonly property real cellW: (width - 10) / 3

                            width: parent.width - gameBtn.width - 10
                            height: 48
                            radius: 24
                            color: pal.s2

                            // Sliding active white pill
                            Rectangle {
                                x: 5 + powerModePill.cellW * root.powerProfileIndex
                                y: 5
                                width: powerModePill.cellW
                                height: parent.height - 10
                                radius: height / 2
                                color: pal.fg

                                Behavior on x {
                                    enabled: root.visible

                                    NumberAnimation {
                                        duration: pal.glideMs
                                        easing.type: Easing.OutQuart
                                    }
                                }
                            }

                            Repeater {
                                model: root.powerModes

                                Item {
                                    id: pmCell

                                    required property var modelData
                                    required property int index

                                    readonly property bool selected: root.powerProfileIndex === pmCell.index

                                    x: 5 + powerModePill.cellW * pmCell.index
                                    width: powerModePill.cellW
                                    height: powerModePill.height

                                    Row {
                                        anchors.centerIn: parent
                                        spacing: 7

                                        Row {
                                            anchors.verticalCenter: parent.verticalCenter
                                            spacing: 2

                                            Repeater {
                                                model: 3

                                                Rectangle {
                                                    required property int index

                                                    anchors.bottom: parent.bottom
                                                    width: 2.5
                                                    height: 5 + index * 3
                                                    radius: 1.25
                                                    color: index <= pmCell.index
                                                        ? (pmCell.selected ? pal.ink : pal.fg)
                                                        : (pmCell.selected ? pal.mute : pal.s3)
                                                }
                                            }
                                        }

                                        GlyphLabel {
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: String(pmCell.modelData.label)
                                            px: 10
                                            color: pmCell.selected ? pal.ink : pal.grey
                                        }
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            if (root.services?.power && typeof root.services.power.setProfile === "function")
                                                root.services.power.setProfile(pmCell.modelData.id);
                                        }
                                    }
                                }
                            }
                        }

                        // Game mode toggle circle
                        Rectangle {
                            id: gameBtn

                            width: 48
                            height: 48
                            radius: 24
                            color: root.gameMode ? pal.fg : pal.s2

                            Behavior on color {
                                enabled: root.visible

                                ColorAnimation {
                                    duration: pal.glideMs
                                }
                            }

                            // Dot-cross D-pad emblem
                            Item {
                                anchors.centerIn: parent
                                width: 14
                                height: 14

                                readonly property color dpadInk: root.gameMode ? pal.ink : pal.fg

                                Rectangle { x: 5; y: 0; width: 4; height: 4; radius: 2; color: parent.dpadInk }
                                Rectangle { x: 0; y: 5; width: 4; height: 4; radius: 2; color: parent.dpadInk }
                                Rectangle { x: 10; y: 5; width: 4; height: 4; radius: 2; color: parent.dpadInk }
                                Rectangle { x: 5; y: 10; width: 4; height: 4; radius: 2; color: parent.dpadInk }
                                Rectangle {
                                    visible: root.gameMode
                                    x: 5
                                    y: 5
                                    width: 4
                                    height: 4
                                    radius: 2
                                    color: pal.accent
                                }
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (root.services?.system && typeof root.services.system.toggleGameMode === "function")
                                        root.services.system.toggleGameMode();
                                }
                            }
                        }
                    }

                    // 6. Mini media player card (shown when a player is active)
                    Rectangle {
                        visible: root.hasMedia
                        width: parent.width
                        height: 74
                        radius: 24
                        color: pal.s2

                        Rectangle {
                            id: artDisc

                            x: 12
                            anchors.verticalCenter: parent.verticalCenter
                            width: 50
                            height: 50
                            radius: 25
                            color: pal.s3
                            clip: true

                            Image {
                                id: artImage

                                anchors.fill: parent
                                visible: status === Image.Ready
                                source: (root.visible && root.mediaArtUrl !== "") ? root.mediaArtUrl : ""
                                sourceSize: Qt.size(50, 50)
                                fillMode: Image.PreserveAspectCrop
                                asynchronous: true
                            }

                            GlyphRing {
                                visible: artImage.status !== Image.Ready
                                anchors {
                                    fill: parent
                                    margins: 10
                                }
                                count: 12
                                dotSize: 2.5
                                value: 1.0
                                onColor: root.mediaPlaying ? pal.fg : pal.grey
                                offColor: pal.mute
                                animated: false
                            }

                            Rectangle {
                                visible: artImage.status !== Image.Ready
                                anchors.centerIn: parent
                                width: 6
                                height: 6
                                radius: 3
                                color: root.mediaPlaying ? pal.accent : pal.grey
                            }
                        }

                        Column {
                            anchors {
                                left: artDisc.right
                                leftMargin: 12
                                right: mediaControlsRow.left
                                rightMargin: 10
                                verticalCenter: parent.verticalCenter
                            }
                            spacing: 2

                            Text {
                                width: parent.width
                                textFormat: Text.PlainText
                                elide: Text.ElideRight
                                text: root.mediaTitle !== "" ? root.mediaTitle : root.tr("Playing")
                                font {
                                    family: fonts.ui
                                    pixelSize: 14
                                    weight: Font.DemiBold
                                }
                                color: pal.fg
                            }

                            Text {
                                visible: root.mediaArtist !== ""
                                width: parent.width
                                textFormat: Text.PlainText
                                elide: Text.ElideRight
                                text: root.mediaArtist
                                font {
                                    family: fonts.ui
                                    pixelSize: 12
                                }
                                color: pal.grey
                            }
                        }

                        Row {
                            id: mediaControlsRow

                            anchors {
                                right: parent.right
                                rightMargin: 12
                                verticalCenter: parent.verticalCenter
                            }
                            spacing: 6

                            Rectangle {
                                width: 28
                                height: 28
                                radius: 14
                                color: "transparent"

                                GlyphLabel {
                                    anchors.centerIn: parent
                                    text: "‹‹"
                                    px: 11
                                    color: pal.grey
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        if (root.services?.media && typeof root.services.media.previous === "function")
                                            root.services.media.previous();
                                    }
                                }
                            }

                            Rectangle {
                                width: 36
                                height: 36
                                radius: 18
                                color: pal.fg

                                // Pause two bars or Play dot/bar
                                Row {
                                    visible: root.mediaPlaying
                                    anchors.centerIn: parent
                                    spacing: 3

                                    Rectangle { width: 3; height: 10; radius: 1; color: pal.ink }
                                    Rectangle { width: 3; height: 10; radius: 1; color: pal.ink }
                                }

                                Rectangle {
                                    visible: !root.mediaPlaying
                                    anchors.centerIn: parent
                                    width: 8
                                    height: 8
                                    radius: 4
                                    color: pal.ink
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        if (root.services?.media && typeof root.services.media.playPause === "function")
                                            root.services.media.playPause();
                                    }
                                }
                            }

                            Rectangle {
                                width: 28
                                height: 28
                                radius: 14
                                color: "transparent"

                                GlyphLabel {
                                    anchors.centerIn: parent
                                    text: "››"
                                    px: 11
                                    color: pal.grey
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        if (root.services?.media && typeof root.services.media.next === "function")
                                            root.services.media.next();
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // Small word that does something
    component TextAction: GlyphLabel {
        id: action

        readonly property bool hovered: actionArea.containsMouse

        signal triggered

        px: 10
        color: action.hovered ? pal.accent : pal.fg

        MouseArea {
            id: actionArea

            anchors { fill: parent; margins: -6 }
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: action.triggered()
        }
    }

    // Inline component: large Wi-Fi / Bluetooth connectivity pill
    component ConnectivityPill: Rectangle {
        id: pillRoot

        property bool activeOn: false
        property bool expanded: false
        property string titleText: ""
        property string subText: ""
        property bool isWifiIcon: true

        signal toggled
        signal expandRequested

        height: 68
        radius: 34
        color: pillRoot.activeOn ? pal.fg : pal.s2

        Behavior on color {
            enabled: root.visible

            ColorAnimation {
                duration: pal.glideMs
            }
        }

        // Left body click toggles radio; right-click opens picker
        MouseArea {
            anchors {
                left: parent.left
                top: parent.top
                bottom: parent.bottom
                right: chevronBtn.left
            }
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            cursorShape: Qt.PointingHandCursor
            onClicked: mouse => {
                if (mouse.button === Qt.RightButton)
                    pillRoot.expandRequested();
                else
                    pillRoot.toggled();
            }
        }

        Rectangle {
            id: iconDisc

            x: 10
            anchors.verticalCenter: parent.verticalCenter
            width: 46
            height: 46
            radius: 23
            color: pillRoot.activeOn ? pal.ink : pal.s3

            // 6-dot Wi-Fi fan or 5-dot Bluetooth diamond
            Item {
                visible: pillRoot.isWifiIcon
                anchors.centerIn: parent
                width: 14
                height: 12

                readonly property color dotInk: pillRoot.activeOn ? pal.fg : pal.grey

                Rectangle { x: 6; y: 9; width: 2; height: 2; radius: 1; color: parent.dotInk }
                Rectangle { x: 3; y: 5; width: 2; height: 2; radius: 1; color: parent.dotInk }
                Rectangle { x: 9; y: 5; width: 2; height: 2; radius: 1; color: parent.dotInk }
                Rectangle { x: 0; y: 2; width: 2; height: 2; radius: 1; color: parent.dotInk }
                Rectangle { x: 6; y: 1; width: 2; height: 2; radius: 1; color: parent.dotInk }
                Rectangle { x: 12; y: 2; width: 2; height: 2; radius: 1; color: parent.dotInk }
            }

            Item {
                visible: !pillRoot.isWifiIcon
                anchors.centerIn: parent
                width: 10
                height: 12

                readonly property color btInk: pillRoot.activeOn ? pal.fg : pal.grey

                Rectangle { x: 4; y: 1; width: 2; height: 2; radius: 1; color: parent.btInk }
                Rectangle { x: 1; y: 5; width: 2; height: 2; radius: 1; color: parent.btInk }
                Rectangle { x: 4; y: 5; width: 2; height: 2; radius: 1; color: parent.btInk }
                Rectangle { x: 7; y: 5; width: 2; height: 2; radius: 1; color: parent.btInk }
                Rectangle { x: 4; y: 9; width: 2; height: 2; radius: 1; color: parent.btInk }
            }
        }

        Column {
            anchors {
                left: iconDisc.right
                leftMargin: 10
                right: chevronBtn.left
                rightMargin: 4
                verticalCenter: parent.verticalCenter
            }
            spacing: 1

            Text {
                width: parent.width
                textFormat: Text.PlainText
                elide: Text.ElideRight
                text: pillRoot.titleText
                font {
                    family: fonts.ui
                    pixelSize: 14
                    weight: Font.DemiBold
                }
                color: pillRoot.activeOn ? pal.ink : pal.fg
            }

            GlyphLabel {
                width: parent.width
                elide: Text.ElideRight
                text: pillRoot.subText
                px: 9
                color: pillRoot.activeOn ? pal.ink : pal.grey
                opacity: pillRoot.activeOn ? 0.68 : 1.0
            }
        }

        Item {
            id: chevronBtn

            anchors {
                right: parent.right
                rightMargin: 8
                verticalCenter: parent.verticalCenter
            }
            width: 28
            height: 44

            GlyphLabel {
                anchors.centerIn: parent
                text: pillRoot.expanded ? "▴" : "▾"
                px: 11
                color: pillRoot.activeOn ? pal.ink : pal.grey
            }

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: pillRoot.expandRequested()
            }
        }
    }

    // Inline component: circular 62px quick toggle tile
    component QuickCircleTile: Column {
        id: tileRoot

        property bool activeOn: false
        property string labelText: ""
        property string glyphKind: "dnd"

        signal triggered

        spacing: 7

        Rectangle {
            id: tileDisc

            anchors.horizontalCenter: parent.horizontalCenter
            width: 60
            height: 60
            radius: 30
            color: tileRoot.activeOn ? pal.fg : pal.s2

            Behavior on color {
                enabled: root.visible

                ColorAnimation {
                    duration: pal.glideMs
                }
            }

            readonly property color iconInk: tileRoot.activeOn ? pal.ink : pal.fg

            // DND: circle with horizontal minus bar
            Item {
                visible: tileRoot.glyphKind === "dnd"
                anchors.centerIn: parent
                width: 16
                height: 16

                Rectangle {
                    anchors.fill: parent
                    radius: 8
                    color: "transparent"
                    border {
                        width: 1.6
                        color: tileDisc.iconInk
                    }
                }

                Rectangle {
                    anchors.centerIn: parent
                    width: 8
                    height: 1.8
                    radius: 0.9
                    color: tileDisc.iconInk
                }
            }

            // Caffeine: cup body + handle
            Item {
                visible: tileRoot.glyphKind === "caffeine"
                anchors.centerIn: parent
                width: 16
                height: 14

                Rectangle {
                    x: 1
                    y: 3
                    width: 10
                    height: 9
                    radius: 3
                    color: "transparent"
                    border {
                        width: 1.6
                        color: tileDisc.iconInk
                    }
                }

                Rectangle {
                    x: 10
                    y: 4
                    width: 4
                    height: 5
                    radius: 2.5
                    color: "transparent"
                    border {
                        width: 1.5
                        color: tileDisc.iconInk
                    }
                }
            }

            // Mic: capsule + base
            Item {
                visible: tileRoot.glyphKind === "mic"
                anchors.centerIn: parent
                width: 14
                height: 16

                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 1
                    width: 6
                    height: 9
                    radius: 3
                    color: tileDisc.iconInk
                }

                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 12
                    width: 10
                    height: 1.8
                    radius: 0.9
                    color: tileDisc.iconInk
                }
            }

            // Dark mode: half-filled contrast circle
            Item {
                visible: tileRoot.glyphKind === "dark"
                anchors.centerIn: parent
                width: 16
                height: 16

                Rectangle {
                    anchors.fill: parent
                    radius: 8
                    color: "transparent"
                    border {
                        width: 1.6
                        color: tileDisc.iconInk
                    }
                }

                Rectangle {
                    x: 3
                    y: 3
                    width: 5
                    height: 10
                    radius: 2.5
                    color: tileDisc.iconInk
                }
            }

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: tileRoot.triggered()
            }
        }

        GlyphLabel {
            anchors.horizontalCenter: parent.horizontalCenter
            text: tileRoot.labelText
            px: 10
            color: tileRoot.activeOn ? pal.fg : pal.grey
        }
    }

    // Inline component: Glyph dot-track pill slider (filled white pill on left, row of dots on right)
    component DotTrackSlider: Rectangle {
        id: sliderRoot

        property real value: 0.5
        property bool muted: false
        property bool isBrightness: false

        signal moved(real nextVal)
        signal iconClicked

        readonly property real shownVal: Math.max(0, dragArea.pressed ? dragArea.dragValue : sliderRoot.value)
        readonly property real barVal: Math.min(1, sliderRoot.shownVal)

        height: 48
        radius: 24
        color: pal.s2

        // Unfilled background dot track
        Row {
            x: 12
            anchors.verticalCenter: parent.verticalCenter
            spacing: 8

            Repeater {
                model: Math.max(0, Math.floor((sliderRoot.width - 24) / 11))

                Rectangle {
                    width: 3
                    height: 3
                    radius: 1.5
                    color: pal.mute
                }
            }
        }

        // Filled foreground pill
        Rectangle {
            width: Math.max(height, Math.round(sliderRoot.width * sliderRoot.barVal))
            height: parent.height
            radius: 24
            color: sliderRoot.muted ? pal.s3 : pal.fg

            // Left icon inside filled pill
            Item {
                id: sliderIconSlot

                x: 15
                anchors.verticalCenter: parent.verticalCenter
                width: 18
                height: 18

                readonly property color fgInk: sliderRoot.muted ? pal.danger : pal.ink

                // Brightness 8-dot sun
                Item {
                    visible: sliderRoot.isBrightness
                    anchors.fill: parent

                    GlyphRing {
                        anchors.fill: parent
                        count: 8
                        dotSize: 2.2
                        value: 1.0
                        onColor: sliderIconSlot.fgInk
                        offColor: pal.mute
                        animated: false
                    }

                    Rectangle {
                        anchors.centerIn: parent
                        width: 5
                        height: 5
                        radius: 2.5
                        color: sliderIconSlot.fgInk
                    }
                }

                // Volume speaker
                Item {
                    visible: !sliderRoot.isBrightness
                    anchors.centerIn: parent
                    width: 15
                    height: 12

                    Rectangle { x: 0; y: 4; width: 3; height: 4; radius: 1; color: sliderIconSlot.fgInk }
                    Rectangle { x: 3; y: 2; width: 3; height: 8; radius: 1.5; color: sliderIconSlot.fgInk }
                    Rectangle {
                        visible: sliderRoot.muted
                        x: 9
                        y: 4
                        width: 4
                        height: 4
                        radius: 2
                        color: pal.danger
                    }
                    Rectangle {
                        visible: !sliderRoot.muted
                        x: 8
                        y: 5
                        width: 2
                        height: 2
                        radius: 1
                        color: sliderIconSlot.fgInk
                    }
                    Rectangle {
                        visible: !sliderRoot.muted && sliderRoot.shownVal > 0.5
                        x: 12
                        y: 3
                        width: 2
                        height: 6
                        radius: 1
                        color: sliderIconSlot.fgInk
                    }
                }
            }
        }

        // Right numeric percentage capsule
        Rectangle {
            anchors {
                right: parent.right
                rightMargin: 10
                verticalCenter: parent.verticalCenter
            }
            width: pctLabel.implicitWidth + 14
            height: 24
            radius: 12
            color: pal.s1

            GlyphLabel {
                id: pctLabel

                anchors.centerIn: parent
                text: String(Math.round(sliderRoot.shownVal * 100))
                px: 10
                color: sliderRoot.muted ? pal.danger : pal.fg
            }
        }

        // Drag & wheel handler across track
        MouseArea {
            id: dragArea

            property real dragValue: 0
            property bool dragged: false

            anchors {
                left: parent.left
                leftMargin: sliderRoot.isBrightness ? 0 : 42
                right: parent.right
                top: parent.top
                bottom: parent.bottom
            }
            preventStealing: true
            cursorShape: Qt.PointingHandCursor

            function applyAt(px: real): void {
                const trackX = px + (sliderRoot.isBrightness ? 0 : 42);
                const frac = Math.max(0, Math.min(1, trackX / Math.max(1, sliderRoot.width)));
                dragValue = frac;
                sliderRoot.moved(frac);
            }

            onPressed: mouse => applyAt(mouse.x)
            onPositionChanged: mouse => {
                if (pressed)
                    applyAt(mouse.x);
            }
        }

        // Left icon click area on volume slider toggles mute
        MouseArea {
            visible: !sliderRoot.isBrightness
            x: 0
            y: 0
            width: 42
            height: parent.height
            cursorShape: Qt.PointingHandCursor
            onClicked: sliderRoot.iconClicked()
        }

        WheelHandler {
            id: sliderWheel

            property int scrollAccum: 0

            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
            onWheel: event => {
                const raw = event.angleDelta.y !== 0 ? event.angleDelta.y : event.angleDelta.x;
                const res = root.accumulateWheelSteps(sliderWheel.scrollAccum, raw);
                sliderWheel.scrollAccum = res.accum;
                if (res.steps !== 0) {
                    const nextV = Math.max(0, Math.min(1, sliderRoot.shownVal + res.steps * 0.05));
                    sliderRoot.moved(nextV);
                }
                event.accepted = true;
            }
        }
    }
}
