// SPDX-License-Identifier: GPL-3.0-or-later
// From: upstream/glyph-rice/config/quickshell/glyph/quick/Quick.qml
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import "../../../styles/nothing"
import "../../../styles/nothing/glyph"

// qmllint disable uncreatable-type
PanelWindow {
    // qmllint enable uncreatable-type
    id: root

    required property var tokens
    required property var services
    required property var bus
    property bool committed: false
    property bool open: false

    property string pick: ""
    property real bright: 1

    readonly property string screenNameKey: root.screen?.name ?? ""
    readonly property real t: motion.progress
    readonly property var net: root.services.network
    readonly property var bt: root.services.bluetooth
    readonly property var audio: root.services.audio
    readonly property var power: root.services.power
    readonly property var capture: root.services.capture ?? null
    readonly property var security: root.services.security ?? null
    readonly property var media: root.services.media
    readonly property var notes: Array.from(root.services.notifications?.list ?? [])
    readonly property var vpns: Array.from(root.net.vpns ?? [])
    readonly property bool vpnOn: root.vpns.some(v => v.connected)
    readonly property bool wifiThere: !["service", "adapter"].includes(root.net.wifiProblem)
    readonly property bool recording: Boolean(root.capture?.recording) || (root.capture?.counting ?? 0) > 0
    readonly property bool hasPlayer: Boolean(root.media.playing) || String(root.media.title) !== ""
    readonly property var guards: Array.from(root.security?.modes ?? [])

    readonly property string wifiSub: {
        if (!root.wifiThere)
            return root.tr("unavailable");
        if (!root.net.wifiEnabled)
            return root.net.airplane ? root.tr("airplane mode") : root.tr("off");
        if (root.net.connectingSsid)
            return root.tr("connecting");
        if (root.net.portal)
            return `${root.tr("sign in")} · ${root.net.ssid}`;
        if (root.net.ssid !== "")
            return root.net.type === "wifi" && root.net.online === false ? root.tr("no internet") : root.net.ssid;
        return root.net.type === "ethernet" && root.net.connected ? root.tr("cable in use") : root.tr("no network");
    }
    readonly property string btSub: !root.bt.available ? root.tr("unavailable") : !root.bt.enabled ? root.tr("off")
        : Array.from(root.bt.devices ?? []).find(d => d.connected && d.name)?.name ?? root.tr("on")

    readonly property var tiles: [
        { id: "dnd", icon: "\u{F009B}", name: root.tr("dnd"), on: Boolean(root.services.notifications?.dnd), there: true },
        { id: "night", icon: "\u{F0594}", name: root.tr("night"), on: root.services.system.nightLight, there: root.services.system.hasNightLight },
        { id: "airplane", icon: "\u{F001D}", name: root.tr("airplane"), on: root.net.airplane, there: root.wifiThere || root.bt.available },
        { id: "awake", icon: "\u{F0176}", name: root.power.awake && root.power.awakeLeft ? root.power.awakeLeft : root.tr("caffeine"), on: root.services.system.idleInhibit, there: true, box: true },
        { id: "mic", icon: root.audio.micMuted ? "\u{F036D}" : "\u{F036C}", name: root.tr("mic"), on: !root.audio.micMuted, there: true },
        { id: "rec", icon: "\u{F044A}", name: root.capture?.recording ? root.capture.recordTime : root.tr("record"), on: root.recording, there: String(root.capture?.recorder ?? "") !== "", box: true },
        { id: "vpn", icon: "\u{F0483}", name: root.tr("vpn"), on: root.vpnOn, there: true, box: true },
        { id: "saver", icon: "\u{F12A2}", name: root.tr("saver"), on: Boolean(root.power.saver), there: Boolean(root.power.hasSaver) && root.power.hasBattery },
        { id: "dark", icon: "\u{F050E}", name: root.tr("dark"), on: !Theme.light, there: true }
    ].filter(tile => tile.there)

    readonly property bool surfaceReady: true
    readonly property bool mustMap: false
    readonly property string surfaceNamespace: WlrLayershell.namespace
    readonly property int reportedExclusiveZone: 0

    function tr(text: string): string {
        return root.services.i18n?.tr(text) ?? text;
    }

    function close(): void {
        root.bus.close("quickSettings", root.screenNameKey);
    }

    function show(what: string): void {
        root.pick = root.pick === what ? "" : what;
        body.contentY = 0;
    }

    function press(what: string): void {
        const s = root.services;
        switch (what) {
        case "dnd":
            return s.notifications.toggleDnd();
        case "night":
            return s.system.setNightLight(!s.system.nightLight);
        case "airplane":
            return s.network.setAirplane(!s.network.airplane);
        case "awake":
            return s.system.toggleIdleInhibit();
        case "mic":
            return s.audio.toggleMicMute();
        case "saver":
            return s.power.setSaver(!s.power.saver);
        case "dark":
            return s.profile.setMode(Theme.light ? "dark" : "light");
        case "rec":
            return root.record(false);
        case "vpn": {
            const on = root.vpns.find(v => v.connected) ?? (root.vpns.length === 1 ? root.vpns[0] : null);
            return on ? root.net.toggleVpn(on.index) : root.show("vpn");
        }
        }
    }

    function record(region: bool): void {
        if (root.recording)
            return root.capture.stopRecording();
        root.close();
        root.capture.recordSoon(region);
    }

    function readBright(): void {
        root.bright = Math.max(0, Math.min(1, Number(root.services.brightness?.levelFor(root.screenNameKey) ?? 1)));
    }

    function move(): void {
        Motion.services = root.services;
        if (root.open && root.committed)
            motion.open();
        else
            motion.close();
    }

    visible: root.committed && (root.open || motion.running)
    onOpenChanged: root.move()
    onCommittedChanged: root.move()
    onVisibleChanged: {
        root.pick = "";
        body.contentY = 0;
        if (root.visible) {
            root.readBright();
            root.security?.refresh?.();
            stage.forceActiveFocus();
        }
    }
    Component.onCompleted: {
        root.readBright();
        root.move();
    }

    color: "transparent"
    anchors { top: true; bottom: true; left: true; right: true }
    WlrLayershell.namespace: "muda-proto-quickSettings-nothing"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.exclusionMode: ExclusionMode.Ignore
    WlrLayershell.keyboardFocus: root.open && root.visible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    Skin {
        tokens: root.tokens
        services: root.services
    }

    PanelMotion {
        id: motion

        enterTime: Math.round(350 * Motion.factor)
        exitTime: Math.round(350 * Motion.factor)
    }

    Connections {
        target: root.services.brightness ?? null

        function onLevelChanged(screenName: string): void {
            if (screenName === "" || screenName === root.screenNameKey)
                root.readBright();
        }
    }

    Rectangle {
        anchors.fill: parent
        color: Theme.bg
        opacity: 0.35 * motion.fade

        MouseArea {
            anchors.fill: parent
            onClicked: root.close()
        }
    }

    FocusScope {
        id: stage

        readonly property real s: Math.max(1, Theme.scaleOf(root.screen))

        width: parent.width / stage.s
        height: parent.height / stage.s
        scale: stage.s
        transformOrigin: Item.TopLeft
        focus: true
        enabled: root.open
        Keys.onEscapePressed: {
            if ((picker.item as Picker)?.closePassword())
                return;
            if (root.pick !== "")
                root.pick = "";
            else
                root.close();
        }

        readonly property Item seen: root.activeFocusItem ?? null
        onSeenChanged: {
            let up = stage.seen;
            while (up && up !== col)
                up = up.parent;
            if (!up || stage.seen === col)
                return;
            const y = stage.seen.mapToItem(col, 0, 0).y;
            const most = Math.max(0, body.contentHeight - body.height);
            if (y < body.contentY + 6)
                body.contentY = Math.max(0, y - 6);
            else if (y + stage.seen.height + 6 > body.contentY + body.height)
                body.contentY = Math.min(most, y + stage.seen.height + 6 - body.height);
        }

        Rectangle {
            id: panel

            readonly property bool under: root.tokens?.position !== "left" && Theme.state.barAt === "top"
            readonly property real maxH: Math.max(200, stage.height - 28 - (panel.under ? 64 : 0))
            readonly property real bodyMax: Math.max(0, panel.maxH - 44 - header.height - 16)

            anchors { right: parent.right; rightMargin: 14 - 24 * (1 - root.t); bottom: parent.bottom; bottomMargin: 14 }
            width: Math.min(470, stage.width - 28)
            height: Math.min(panel.maxH, header.height + 16 + col.height + 44)
            opacity: motion.fade
            radius: Theme.corner(36)
            color: Theme.surf("quick")
            border { width: 1; color: Theme.rim("quick") }

            MouseArea {
                anchors.fill: parent
            }

            Item {
                id: header

                x: 22
                y: 22
                width: parent.width - 44
                height: 54

                Row {
                    x: 6
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 14

                    Num {
                        anchors.verticalCenter: parent.verticalCenter
                        text: `${Theme.hh(root.services.clock.date)}:${Qt.formatTime(root.services.clock.date, "mm")}`
                        font.pixelSize: 44
                    }

                    Lb {
                        anchors.verticalCenter: parent.verticalCenter
                        text: Qt.locale(String(root.services.i18n?.locale || "en_US")).toString(root.services.clock.date, "ddd d MMM")
                    }
                }

                Row {
                    anchors { right: parent.right; rightMargin: 6; verticalCenter: parent.verticalCenter }
                    spacing: 10

                    Round {
                        icon: "\u{F0493}"
                        onTapped: {
                            root.close();
                            root.services.session.openSettings("");
                        }
                    }

                    Round {
                        icon: "\u{F0425}"
                        onTapped: root.bus.open("power", root.screenNameKey)
                    }
                }
            }

            Flickable {
                id: body

                x: 22
                y: header.y + header.height + 16
                width: parent.width - 44
                height: Math.min(col.height, panel.bodyMax)
                contentWidth: width
                contentHeight: col.height
                clip: contentHeight > height
                interactive: contentHeight > height
                boundsBehavior: Flickable.StopAtBounds

                function clampScroll(): void {
                    body.contentY = Math.min(body.contentY, Math.max(0, body.contentHeight - body.height));
                }
                onContentHeightChanged: body.clampScroll()
                onHeightChanged: body.clampScroll()

                Column {
                    id: col

                    width: parent.width
                    spacing: stage.height < 840 ? 11 : 16

                    Column {
                        id: netSection

                        width: parent.width

                        Row {
                            id: pills

                            width: parent.width
                            spacing: 12

                            Pill {
                                on: root.wifiThere && root.net.wifiEnabled
                                icon: on ? "\u{F05A9}" : "\u{F05AA}"
                                name: root.tr("Wi-Fi")
                                sub: root.wifiSub
                                picked: root.pick === "wifi"
                                onTapped: root.wifiThere ? root.net.toggleWifi() : root.show("wifi")
                                onMenu: root.show("wifi")
                            }

                            Pill {
                                on: root.bt.available && root.bt.enabled
                                icon: on ? "\u{F00AF}" : "\u{F00B2}"
                                name: root.tr("Bluetooth")
                                sub: root.btSub
                                picked: root.pick === "bt"
                                onTapped: root.bt.available ? root.bt.toggle() : root.show("bt")
                                onMenu: root.show("bt")
                            }
                        }

                        Drawer {
                            id: picker

                            shown: root.pick === "wifi" || root.pick === "bt"
                            content: Picker {
                                width: picker.width
                                services: root.services
                                kind: picker.shown ? root.pick : ""
                                max: Math.max(260, panel.bodyMax - 16 - pills.height)
                                onLeaving: root.close()
                                onDone: stage.forceActiveFocus()
                            }
                        }
                    }

                    Column {
                        width: parent.width

                        Grid {
                            width: parent.width
                            columns: 4
                            rowSpacing: 14

                            Repeater {
                                model: ScriptModel {
                                    objectProp: "id"
                                    values: root.tiles
                                }

                                Tile {
                                    required property var modelData

                                    icon: modelData.icon
                                    name: modelData.name
                                    on: Boolean(modelData.on)
                                    picked: root.pick === modelData.id
                                    onTapped: root.press(modelData.id)
                                    onMenu: {
                                        if (modelData.box)
                                            root.show(modelData.id);
                                    }
                                }
                            }
                        }

                        Drawer {
                            id: box

                            property string kind: ""
                            readonly property string wanted: ["rec", "awake", "vpn"].includes(root.pick) ? root.pick : ""
                            onWantedChanged: {
                                if (box.wanted !== "")
                                    box.kind = box.wanted;
                            }

                            shown: box.wanted !== ""
                            content: box.kind === "rec" ? recBox : box.kind === "awake" ? awakeBox : vpnBox
                        }
                    }

                    Choice {
                        visible: String(root.security?.mode ?? "") !== "" && root.guards.length > 0
                        opts: root.guards.map(m => m.title)
                        cur: root.guards.findIndex(m => m.name === root.security?.mode)
                        opacity: root.security?.busy ? 0.5 : 1
                        enabled: !root.security?.busy
                        onPicked: i => root.security.setMode(root.guards[i].name)
                    }

                    Lb {
                        visible: text !== ""
                        width: parent.width
                        wrapMode: Text.Wrap
                        px: 11
                        text: String(root.security?.error || root.security?.trouble || "")
                        color: Theme.fg
                    }

                    Slider {
                        visible: Boolean(root.services.brightness?.canSet(root.screenNameKey))
                        icon: "\u{F00E0}"
                        value: root.bright
                        onMoved: v => {
                            root.bright = v;
                            root.services.brightness.setLevel(root.screenNameKey, v);
                        }
                    }

                    Column {
                        width: parent.width

                        Slider {
                            icon: root.audio.muted ? "\u{F075F}" : "\u{F057E}"
                            value: root.audio.muted ? 0 : root.audio.volume
                            sign: true
                            box: true
                            onMoved: v => {
                                if (root.audio.muted)
                                    root.audio.toggleMute();
                                root.audio.setVolume(v);
                            }
                            onSignTapped: root.audio.toggleMute()
                            onMenu: root.show("sound")
                        }

                        Drawer {
                            shown: root.pick === "sound"
                            content: soundBox
                        }
                    }

                    Row {
                        width: parent.width
                        spacing: 12

                        Rectangle {
                            id: modes

                            readonly property var all: [
                                { id: "power-saver", name: root.tr("eco"), force: 1 },
                                { id: "balanced", name: root.tr("bal"), force: 2 },
                                { id: "performance", name: root.tr("max"), force: 3 }
                            ].filter(m => m.id !== "performance" || root.power.hasPerformanceProfile)
                            readonly property int at: modes.all.findIndex(m => m.id === root.power.profile)
                            readonly property real cell: (width - 12) / modes.all.length

                            visible: root.power.hasProfiles
                            width: parent.width - 54 - 12
                            height: 54
                            radius: Theme.corner(27)
                            color: Theme.tile("quick")

                            Rectangle {
                                visible: modes.at >= 0
                                x: 6 + modes.cell * modes.at
                                y: 6
                                width: modes.cell
                                height: parent.height - 12
                                radius: height / 2
                                color: Theme.fg

                                Behavior on x { enabled: Theme.moving; NumberAnimation { duration: Theme.t; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.glide } }
                            }

                            Repeater {
                                model: modes.all

                                Item {
                                    id: mc

                                    required property int index
                                    required property var modelData
                                    readonly property bool on: modes.at === mc.index

                                    x: 6 + modes.cell * mc.index
                                    y: 6
                                    width: modes.cell
                                    height: modes.height - 12

                                    Row {
                                        anchors.centerIn: parent
                                        spacing: 10

                                        Row {
                                            anchors.verticalCenter: parent.verticalCenter
                                            spacing: 3

                                            Repeater {
                                                model: 4

                                                Rectangle {
                                                    required property int index

                                                    anchors.bottom: parent.bottom
                                                    width: 4
                                                    height: 6 + index * 4
                                                    radius: 2
                                                    color: index <= mc.modelData.force ? (mc.on ? Theme.ink : Theme.fg) : (mc.on ? Theme.mute : Theme.s3)
                                                }
                                            }
                                        }

                                        Lb {
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: mc.modelData.name
                                            color: mc.on ? Theme.ink : Theme.grey
                                        }
                                    }

                                    Tap {
                                        onTapped: root.power.setProfile(mc.modelData.id)
                                    }
                                }
                            }
                        }

                        Rectangle {
                            id: game

                            readonly property bool on: root.services.system.gameMode

                            width: modes.visible ? 54 : parent.width
                            height: 54
                            radius: Theme.corner(27)
                            color: game.on ? Theme.fg : Theme.tile("quick")

                            Behavior on color { ColorAnimation { duration: Theme.t } }

                            Row {
                                anchors.centerIn: parent
                                spacing: 10

                                Icon {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "\u{F0297}"
                                    font.pixelSize: 22
                                    color: game.on ? Theme.ink : Theme.fg
                                }

                                Lb {
                                    visible: !modes.visible
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: root.tr("game mode")
                                    color: game.on ? Theme.ink : Theme.grey
                                }
                            }

                            Tap {
                                onTapped: root.services.system.toggleGameMode()
                            }
                        }
                    }

                    Rectangle {
                        visible: root.hasPlayer
                        width: parent.width
                        height: 86
                        radius: Theme.corner(30)
                        color: Theme.tile("quick")

                        Art {
                            id: art

                            x: 12
                            anchors.verticalCenter: parent.verticalCenter
                            width: 62
                            height: 62
                            step: 4
                            url: root.visible ? String(root.media.artUrl ?? "") : ""
                        }

                        Column {
                            anchors { left: art.right; leftMargin: 16; right: controls.left; rightMargin: 16; verticalCenter: parent.verticalCenter }

                            Text {
                                width: parent.width
                                textFormat: Text.PlainText
                                maximumLineCount: 1
                                elide: Text.ElideRight
                                text: String(root.media.title) || root.tr("Playing")
                                font { family: Theme.ui; pixelSize: 16; weight: Font.DemiBold }
                                color: Theme.fg
                            }

                            Text {
                                visible: text !== ""
                                width: parent.width
                                textFormat: Text.PlainText
                                maximumLineCount: 1
                                elide: Text.ElideRight
                                text: String(root.media.artist ?? "")
                                font { family: Theme.ui; pixelSize: 13 }
                                color: Theme.grey
                            }
                        }

                        Controls {
                            id: controls

                            anchors { right: parent.right; rightMargin: 18; verticalCenter: parent.verticalCenter }
                            size: 20
                            play: 44
                        }
                    }

                    Item {
                        width: parent.width
                        height: 20

                        Lb {
                            x: 6
                            text: root.notes.length > 0 ? `${root.tr("notifications")} · ${root.notes.length}` : root.tr("no notifications")
                        }

                        Lb {
                            anchors.right: parent.right
                            rightPadding: 6
                            visible: root.notes.length > 0
                            text: root.tr("clear all")
                            color: Theme.fg

                            Tap {
                                anchors.margins: -5
                                radius: 8
                                onTapped: root.services.notifications.clearAll()
                            }
                        }
                    }

                    ListView {
                        id: notes

                        property real shown: contentHeight

                        width: parent.width
                        height: Math.max(0, Math.min(notes.shown, Math.max(Math.min(220, panel.bodyMax), panel.bodyMax - y)))
                        visible: root.notes.length > 0
                        clip: true
                        spacing: 10
                        boundsBehavior: Flickable.StopAtBounds
                        keyNavigationEnabled: false
                        model: ScriptModel {
                            objectProp: "id"
                            values: root.visible ? root.notes : []
                        }
                        delegate: NoteCard {
                            required property var modelData

                            note: modelData
                            width: notes.width
                        }

                        Behavior on shown { enabled: Theme.moving && root.open; NumberAnimation { duration: Theme.t; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.glide } }
                    }
                }
            }
        }
    }

    Component {
        id: recBox

        Box {
            Lb {
                x: 4
                text: `${root.tr("recording")} · ${String(root.capture.folder ?? "").split("/").pop()}`
            }

            Choice {
                label: root.tr("sound")
                opts: [root.tr("off"), root.tr("on")]
                cur: root.capture.sound ? 1 : 0
                onPicked: i => root.capture.set("sound", i === 1)
            }

            Choice {
                label: root.tr("mic")
                opts: [root.tr("off"), root.tr("on")]
                cur: root.capture.mic ? 1 : 0
                onPicked: i => root.capture.set("mic", i === 1)
            }

            Choice {
                label: root.tr("3, 2, 1")
                opts: [root.tr("off"), root.tr("on")]
                cur: root.capture.countdown ? 1 : 0
                onPicked: i => root.capture.set("countdown", i === 1)
            }

            Row {
                width: parent.width
                spacing: 6

                Wide {
                    width: root.recording ? parent.width : (parent.width - 6) / 2
                    text: root.recording ? root.tr("stop recording") : root.tr("record the screen")
                    live: root.recording
                    onTapped: root.record(false)
                }

                Wide {
                    visible: !root.recording
                    width: (parent.width - 6) / 2
                    text: root.tr("record an area")
                    onTapped: root.record(true)
                }
            }
        }
    }

    Component {
        id: awakeBox

        Box {
            Lb {
                x: 4
                text: root.power.awake ? `${root.tr("stays awake")}${root.power.awakeLeft ? ` · ${root.power.awakeLeft}` : ""}` : root.tr("stay awake for")
            }

            Choice {
                readonly property var spans: [30, 60, 120, 240, 0]

                opts: spans.map(m => m === 0 ? root.tr("always") : m === 30 ? "30m" : `${m / 60}h`)
                cur: root.power.awakeByHand && !root.power.awakeUntil ? 4 : -1
                onPicked: i => root.power.keepAwake(spans[i])
            }

            Wide {
                visible: Boolean(root.power.awakeByHand)
                width: parent.width
                text: root.tr("let it sleep")
                onTapped: root.power.keepAwake(-1)
            }
        }
    }

    Component {
        id: vpnBox

        Box {
            Lb {
                x: 4
                width: parent.width - 8
                wrapMode: Text.Wrap
                text: root.vpns.length > 0 ? `${root.tr("vpn")} · ${root.vpns.length}` : root.tr("no vpn yet. add one in settings")
            }

            Repeater {
                model: root.vpns

                Column {
                    id: way

                    required property var modelData

                    width: parent.width
                    spacing: 4

                    Rectangle {
                        width: parent.width
                        height: 44
                        radius: Theme.corner(22)
                        color: way.modelData.connected ? Theme.fg : Theme.surf("quick")

                        Text {
                            anchors { left: parent.left; leftMargin: 18; right: wayState.left; rightMargin: 12; verticalCenter: parent.verticalCenter }
                            textFormat: Text.PlainText
                            elide: Text.ElideRight
                            text: way.modelData.name
                            font { family: Theme.ui; pixelSize: 15; weight: Font.DemiBold }
                            color: way.modelData.connected ? Theme.ink : Theme.fg
                        }

                        Lb {
                            id: wayState

                            anchors { right: parent.right; rightMargin: 18; verticalCenter: parent.verticalCenter }
                            px: 10
                            text: way.modelData.busy ? root.tr("connecting") : way.modelData.connected ? root.tr("connected") : root.tr("off")
                            color: way.modelData.connected ? Theme.ink : Theme.grey
                        }

                        Tap {
                            enabled: !way.modelData.busy
                            onTapped: root.net.toggleVpn(way.modelData.index)
                        }
                    }

                    Lb {
                        visible: text !== ""
                        x: 4
                        width: parent.width - 8
                        wrapMode: Text.Wrap
                        px: 10
                        text: String(way.modelData.error ?? "")
                        color: Theme.fg
                    }
                }
            }

            Wide {
                width: parent.width
                text: root.tr("vpn settings")
                onTapped: {
                    root.close();
                    root.services.session.openSettings("network");
                }
            }
        }
    }

    Component {
        id: soundBox

        Box {
            id: sound

            readonly property var eq: root.services.equaliser ?? null
            readonly property var sinks: Array.from(root.audio.sinks ?? [])
            readonly property var players: Array.from(root.audio.streams ?? []).filter(s => s.plays)

            Component.onCompleted: sound.eq?.hold(true)
            Component.onDestruction: sound.eq?.hold(false)

            Lb {
                x: 4
                text: `${root.tr("output")} · ${sound.sinks.length}`
            }

            Repeater {
                model: sound.sinks

                Rectangle {
                    id: out

                    required property var modelData

                    width: parent.width
                    height: 44
                    radius: Theme.corner(22)
                    color: out.modelData.isDefault ? Theme.fg : Theme.surf("quick")

                    Text {
                        anchors { left: parent.left; leftMargin: 18; right: parent.right; rightMargin: 18; verticalCenter: parent.verticalCenter }
                        textFormat: Text.PlainText
                        elide: Text.ElideRight
                        text: out.modelData.name
                        font { family: Theme.ui; pixelSize: 15; weight: Font.DemiBold }
                        color: out.modelData.isDefault ? Theme.ink : Theme.fg
                    }

                    Tap {
                        onTapped: root.audio.setSink(out.modelData.id)
                    }
                }
            }

            Lb {
                x: 4
                visible: sound.players.length > 0
                topPadding: 6
                text: `${root.tr("programs")} · ${sound.players.length}`
            }

            Flickable {
                id: apps

                readonly property real row: 68

                visible: sound.players.length > 0
                width: parent.width
                height: Math.min(5, sound.players.length) * apps.row
                contentHeight: sound.players.length * apps.row
                interactive: contentHeight > height
                clip: interactive
                boundsBehavior: Flickable.StopAtBounds
                onContentHeightChanged: apps.contentY = Math.max(0, Math.min(apps.contentY, apps.contentHeight - apps.height))

                Column {
                    Repeater {
                        model: ScriptModel {
                            objectProp: "id"
                            values: sound.players
                        }

                        Item {
                            id: app

                            required property var modelData
                            required property int index

                            width: apps.width
                            height: apps.row

                            Rectangle {
                                y: 20
                                width: 44
                                height: 44
                                radius: 22
                                color: Theme.surf("quick")

                                AppSign {
                                    anchors.centerIn: parent
                                    width: 22
                                    height: 22
                                    names: [app.modelData.iconName]
                                    role: String(root.services.apps?.identity?.(app.modelData.iconName)?.role ?? "")
                                    opacity: app.modelData.muted ? 0.4 : 1
                                }

                                Tap {
                                    activeFocusOnTab: false
                                    onTapped: root.audio.toggleStreamMute(app.modelData.id)
                                }
                            }

                            Lb {
                                x: 56
                                width: parent.width - x
                                elide: Text.ElideRight
                                px: 11
                                text: app.modelData.name
                            }

                            Slider {
                                x: 52
                                y: 20
                                width: parent.width - x
                                height: 44
                                color: Theme.surf("quick")
                                icon: app.modelData.muted ? "\u{F075F}" : "\u{F057E}"
                                value: app.modelData.muted ? 0 : app.modelData.volume
                                sign: true
                                onMoved: v => root.audio.setStreamVolume(app.modelData.id, v)
                                onSignTapped: root.audio.toggleStreamMute(app.modelData.id)
                                onActiveFocusChanged: {
                                    if (activeFocus)
                                        apps.contentY = Math.max((app.index + 1) * apps.row - apps.height, Math.min(apps.contentY, app.index * apps.row));
                                }
                            }
                        }
                    }
                }
            }

            Choice {
                visible: Boolean(sound.eq?.available)
                label: root.tr("equaliser")
                opts: [root.tr("off"), sound.eq?.presetName ?? ""]
                cur: sound.eq?.on ? 1 : 0
                onPicked: i => {
                    const eq = sound.eq;
                    if (i === 1 && eq.on) {
                        const all = Array.from(eq.presets);
                        const now = all.findIndex(p => p.id === eq.preset(eq.current));
                        eq.pick(eq.current, all[(now + 1) % all.length].id);
                    } else {
                        eq.setOn(eq.current, i === 1);
                    }
                }
            }

            Wide {
                width: parent.width
                text: root.tr("sound settings")
                onTapped: {
                    root.close();
                    root.services.session.openSettings("audio");
                }
            }
        }
    }

    component Drawer: Item {
        id: drawer

        property bool shown: false
        property alias content: loader.sourceComponent
        readonly property alias item: loader.item

        width: parent.width
        height: drawer.shown ? (loader.item as Item)?.height + 16 || 0 : 0
        visible: height > 0
        clip: true

        Behavior on height { enabled: Theme.moving && root.open; NumberAnimation { duration: Theme.t; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.glide } }

        Loader {
            id: loader

            y: 16
            width: parent.width
            active: drawer.shown || drawer.height > 0
        }
    }

    component Box: Rectangle {
        id: boxRoot

        default property alias inside: list.data

        width: parent?.width ?? 0
        height: list.height + 28
        radius: Theme.corner(28)
        color: Theme.tile("quick")

        Column {
            id: list

            x: 14
            y: 14
            width: parent.width - 28
            spacing: 6
        }
    }

    component Wide: Rectangle {
        id: wide

        property alias text: wideText.text
        property bool live: false

        signal tapped

        height: 44
        radius: Theme.corner(22)
        color: Theme.fg

        Row {
            anchors.centerIn: parent
            spacing: 10

            Rectangle {
                visible: wide.live
                anchors.verticalCenter: parent.verticalCenter
                width: 10
                height: 10
                radius: 5
                color: Theme.accent
            }

            Lb {
                id: wideText

                anchors.verticalCenter: parent.verticalCenter
                width: Math.min(implicitWidth, wide.width - 24)
                elide: Text.ElideRight
                px: 11
                color: Theme.ink
            }
        }

        Tap {
            onTapped: wide.tapped()
        }
    }

    component Round: Rectangle {
        id: round

        property string icon

        signal tapped

        width: 44
        height: 44
        radius: 22
        color: Theme.tile("quick")

        Icon {
            anchors.centerIn: parent
            text: round.icon
        }

        Tap {
            onTapped: round.tapped()
        }
    }

    component Pill: Rectangle {
        id: pill

        property bool on
        property bool picked
        property string icon
        property string name
        property string sub

        signal tapped
        signal menu

        width: (col.width - 12) / 2
        height: 76
        radius: Theme.corner(38)
        color: pill.on ? Theme.fg : Theme.tile("quick")

        Behavior on color { ColorAnimation { duration: Theme.t } }

        Tap {
            radius: pill.radius
            onTapped: pill.tapped()
            onMenu: pill.menu()
            Keys.onDownPressed: pill.menu()
        }

        Rectangle {
            id: disc

            x: 12
            anchors.verticalCenter: parent.verticalCenter
            width: 52
            height: 52
            radius: 26
            color: pill.on ? Theme.ink : Theme.s3

            Icon {
                anchors.centerIn: parent
                text: pill.icon
                font.pixelSize: 22
            }
        }

        Column {
            anchors { left: disc.right; leftMargin: 12; right: arrow.left; rightMargin: 8; verticalCenter: parent.verticalCenter }

            Text {
                width: parent.width
                elide: Text.ElideRight
                text: pill.name
                font { family: Theme.ui; pixelSize: 16; weight: Font.DemiBold }
                color: pill.on ? Theme.ink : Theme.fg
            }

            Text {
                width: parent.width
                elide: Text.ElideRight
                textFormat: Text.PlainText
                text: pill.sub
                font { family: Theme.mono; pixelSize: 11; letterSpacing: 0.9; capitalization: Font.AllUppercase }
                color: pill.on ? Theme.ink : Theme.fg
                opacity: 0.6
            }
        }

        Icon {
            id: arrow

            anchors { right: parent.right; rightMargin: 20; verticalCenter: parent.verticalCenter }
            text: "\u{F0140}"
            font.pixelSize: 18
            color: pill.on ? Theme.ink : Theme.fg
            opacity: pill.picked ? 1 : 0.4
            rotation: pill.picked ? 180 : 0

            Behavior on rotation { NumberAnimation { duration: Theme.t; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.glide } }
        }

        Tap {
            anchors { fill: undefined; right: parent.right; top: parent.top; bottom: parent.bottom }
            width: 52
            radius: 26
            onTapped: pill.menu()
            onMenu: pill.menu()
        }
    }

    component Tile: Column {
        id: tile

        property bool on
        property bool picked
        property string icon
        property string name

        signal tapped
        signal menu

        width: col.width / 4
        spacing: 8

        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            width: 68
            height: 68
            radius: 34
            color: tile.on ? Theme.fg : Theme.tile("quick")

            Behavior on color { ColorAnimation { duration: Theme.t } }

            Icon {
                anchors.centerIn: parent
                text: tile.icon
                font.pixelSize: 24
                color: tile.on ? Theme.ink : Theme.fg
            }

            Tap {
                onTapped: tile.tapped()
                onMenu: tile.menu()
            }
        }

        Lb {
            anchors.horizontalCenter: parent.horizontalCenter
            width: Math.min(implicitWidth, tile.width - 4)
            elide: Text.ElideRight
            text: tile.name
            px: 10
            color: tile.picked ? Theme.fg : Theme.grey
        }
    }

    component Slider: Rectangle {
        id: sl

        property real value
        property string icon
        property bool sign: false
        property bool box: false
        readonly property real shown: Math.max(0, area.pressed ? area.v : sl.value)

        signal moved(real v)
        signal signTapped
        signal menu

        width: col.width
        height: 54
        radius: Theme.corner(27)
        color: Theme.tile("quick")
        activeFocusOnTab: true
        Keys.onPressed: event => {
            const by = [Qt.Key_Left, Qt.Key_Down].includes(event.key) ? -0.05 : [Qt.Key_Right, Qt.Key_Up].includes(event.key) ? 0.05 : 0;
            if (by !== 0)
                sl.moved(Math.max(0, Math.min(1, sl.shown + by)));
            else if (sl.sign && [Qt.Key_Return, Qt.Key_Enter, Qt.Key_Space].includes(event.key) && !(event.modifiers & Qt.ShiftModifier))
                sl.signTapped();
            else if (sl.box && [Qt.Key_Menu, Qt.Key_Return].includes(event.key))
                sl.menu();
            else
                return;
            event.accepted = true;
        }

        Rectangle {
            anchors { fill: parent; margins: -4 }
            visible: sl.activeFocus
            radius: sl.radius + 4
            color: "transparent"
            border { width: 2; color: Theme.fg }
        }

        Row {
            x: 10
            anchors.verticalCenter: parent.verticalCenter
            spacing: 11 - 2.8

            Repeater {
                model: Math.max(0, Math.floor((sl.width - 20) / 11) + 1)

                Rectangle {
                    width: 2.8
                    height: 2.8
                    radius: 1.4
                    color: Theme.mute
                }
            }
        }

        Rectangle {
            width: Math.max(height, sl.width * Math.min(1, sl.shown))
            height: parent.height
            radius: Theme.corner(27)
            color: Theme.fg

            Icon {
                x: 18
                anchors.verticalCenter: parent.verticalCenter
                text: sl.icon
                font.pixelSize: 21
                color: Theme.ink
            }
        }

        MouseArea {
            id: area

            property real v
            property real wacc: 0

            anchors.fill: parent
            preventStealing: true
            cursorShape: Qt.PointingHandCursor
            acceptedButtons: Qt.LeftButton | Qt.RightButton

            function set(x: real): void {
                area.v = Math.max(0, Math.min(1, x / area.width));
                sl.moved(area.v);
            }
            onPressed: e => {
                if (e.button === Qt.RightButton) {
                    if (sl.box)
                        sl.menu();
                    e.accepted = false;
                } else {
                    area.set(e.x);
                }
            }
            onPositionChanged: e => area.set(e.x)
            onWheel: e => {
                area.wacc += (e.inverted ? -1 : 1) * (e.angleDelta.y || -e.angleDelta.x) / 120 * 0.05 * (e.phase === Qt.NoScrollPhase ? 1 : 0.25);
                if (Math.abs(area.wacc) < 0.02)
                    return;
                sl.moved(Math.max(0, Math.min(1, sl.shown + area.wacc)));
                area.wacc = 0;
            }
        }

        Tap {
            visible: sl.sign
            anchors { fill: undefined; left: parent.left; top: parent.top; bottom: parent.bottom }
            width: 54
            activeFocusOnTab: false
            onTapped: sl.signTapped()
            onMenu: sl.menu()
        }

        Rectangle {
            anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
            width: number.width + 16
            height: number.height + 8
            radius: Theme.corner(10)
            color: Theme.s2

            Lb {
                id: number

                anchors.centerIn: parent
                text: Math.round(sl.shown * 100)
            }

            Tap {
                enabled: sl.box
                visible: sl.box
                radius: 10
                activeFocusOnTab: false
                onTapped: sl.menu()
                onMenu: sl.menu()
            }
        }
    }
}
