// SPDX-License-Identifier: GPL-3.0-or-later
// From: upstream/glyph-rice/config/quickshell/glyph/quick/Quick.qml
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import qs.pieces
import "../../../styles/nothing"
import "../../../styles/nothing/glyph"

PanelView {
    id: root

    required property ShellScreen screen
    required property var tokens
    required property var services
    required property var bus
    property bool open: false

    property string pick: ""
    property real bright: 1

    readonly property string screenNameKey: root.screen?.name ?? ""
    readonly property real t: way.progress
    readonly property var net: root.services.network
    readonly property var bt: root.services.bluetooth
    readonly property var audio: root.services.audio
    readonly property var power: root.services.power
    readonly property var security: root.services.security ?? null
    readonly property var media: root.services.media
    readonly property var notes: Array.from(root.services.notifications?.list ?? [])
    readonly property bool hasPlayer: Boolean(root.media.playing) || String(root.media.title) !== ""
    readonly property var guards: Array.from(root.security?.modes ?? [])

    readonly property string wifiSub: {
        if (!quick.wifiThere)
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

    readonly property var faces: ({
            notifications: { icon: "\u{F009B}", name: root.tr("dnd") },
            nightLight: { icon: "\u{F0594}", name: root.tr("night") },
            airplane: { icon: "\u{F001D}", name: root.tr("airplane") },
            idleInhibitor: { icon: "\u{F0176}", name: root.power.awake && root.power.awakeLeft || root.tr("caffeine"), box: awakeBox },
            mic: { icon: root.audio.micMuted ? "\u{F036D}" : "\u{F036C}", name: root.tr("mic") },
            record: { icon: "\u{F044A}", name: root.visible && root.services.capture.recording ? root.services.capture.recordTime : root.tr("record"), box: recordBox },
            vpn: { icon: "\u{F0483}", name: root.tr("vpn"), box: vpnBox },
            energySaver: { icon: "\u{F12A2}", name: root.tr("saver"), hidden: !root.power.hasBattery },
            darkMode: { icon: "\u{F050E}", name: root.tr("dark") }
        })

    function tr(text: string): string {
        return root.services.i18n?.tr(text) ?? text;
    }

    function close(): void {
        root.closeRequested();
    }

    function show(what: string): void {
        root.pick = root.pick === what ? "" : what;
        body.contentY = 0;
    }

    function openSettings(page: string): void {
        root.close();
        root.services.session.openSettings(page);
    }

    function press(id: string): void {
        if (!quick.press(id))
            root.show(id);
    }

    QuickSwitches {
        id: quick

        services: root.services
        onLeaving: root.close()
    }

    function readBright(): void {
        root.bright = Math.max(0, Math.min(1, Number(root.services.brightness?.levelFor(root.screenNameKey) ?? 1)));
    }

    motion: way
    firstFocus: stage
    onVisibleChanged: {
        root.pick = "";
        body.contentY = 0;
    }
    onOpening: {
        root.readBright();
        root.security?.refresh?.();
    }

    PanelMotion {
        id: way

        enterTime: Math.round(350 * Motion.factor)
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
        opacity: 0.35 * way.fade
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

        readonly property Item seen: stage.Window.activeFocusItem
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
            opacity: way.fade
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
                        onTapped: root.openSettings("")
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
                                on: quick.all.network.on
                                icon: on ? "\u{F05A9}" : "\u{F05AA}"
                                name: root.tr("Wi-Fi")
                                sub: root.wifiSub
                                picked: root.pick === "network"
                                onTapped: root.press("network")
                                onMenu: root.show("network")
                            }

                            Pill {
                                on: quick.all.bluetooth.on
                                icon: on ? "\u{F00AF}" : "\u{F00B2}"
                                name: root.tr("Bluetooth")
                                sub: root.btSub
                                picked: root.pick === "bluetooth"
                                onTapped: root.press("bluetooth")
                                onMenu: root.show("bluetooth")
                            }
                        }

                        Drawer {
                            id: picker

                            shown: root.pick === "network" || root.pick === "bluetooth"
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
                                    values: Object.keys(root.faces).filter(id => quick.all[id].there && !root.faces[id].hidden)
                                }

                                Tile {
                                    id: one

                                    required property string modelData
                                    readonly property var face: root.faces[one.modelData]

                                    icon: one.face.icon
                                    name: one.face.name
                                    on: quick.all[one.modelData].on
                                    picked: root.pick === one.modelData
                                    onTapped: root.press(one.modelData)
                                    onMenu: {
                                        if (one.face.box)
                                            root.show(one.modelData);
                                    }
                                }
                            }
                        }

                        Drawer {
                            id: box

                            readonly property Component wanted: root.faces[root.pick]?.box ?? null
                            onWantedChanged: {
                                if (box.wanted)
                                    box.content = box.wanted;
                            }

                            shown: box.wanted !== null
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
                            content: SoundBox {
                                services: root.services
                                onSettingsRequested: page => root.openSettings(page)
                            }
                        }
                    }

                    Row {
                        width: parent.width
                        spacing: 12

                        Modes {
                            id: modes

                            services: root.services
                            width: parent.width - 54 - 12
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
        id: recordBox

        RecordBox {
            services: root.services
            switches: quick
        }
    }

    Component {
        id: awakeBox

        AwakeBox {
            services: root.services
        }
    }

    Component {
        id: vpnBox

        VpnBox {
            services: root.services
            onSettingsRequested: page => root.openSettings(page)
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
}
