// SPDX-License-Identifier: GPL-3.0-or-later
// From: upstream/glyph-rice/config/quickshell/glyph/bar/Bar.qml
// The signs at the end of the bar. One Sign says all of it: when it is there, what it shows, says and does
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Shapes
import qs.pieces
import "../../../styles/nothing"
import "../../../styles/nothing/glyph"

Pile {
    id: root

    required property var bar
    required property PowerCard power
    readonly property var services: root.bar.services
    readonly property GlyphPalette colours: root.bar.colours
    property Sign under: null
    readonly property Item powerSign: root.under?.opensPower ? root.under : null
    readonly property bool onMode: root.under === mode
    readonly property bool dims: root.services.brightness.canSet(root.bar.screenNameKey)

    function hideTip(): void {
        tipSoon.stop();
        tip.on = false;
    }

    function leave(sign: Sign): void {
        if (root.under === sign)
            root.under = null;
    }

    onUnderChanged: {
        root.hideTip();
        if (root.under)
            tipSoon.start();
    }
    spacing: 20

    Timer { id: tipSoon; interval: 500; onTriggered: tip.on = !root.bar.menuOpen }

    BarTip {
        id: tip

        property bool on: false

        bar: root.bar
        text: tip.on && root.under ? root.under.tip : ""
    }

    component Sign: Item {
        id: sign

        property string slot: ""
        property var press: sign.slot === "" ? null : () => root.bar.toggle(sign.slot)
        property var altPress: null
        property string menu: ""
        property string tip: ""
        property bool opensPower: false
        property string glyph: ""
        property bool lit: false
        readonly property color ink: sign.lit || root.under === sign ? root.colours.fg : root.colours.grey
        default property Item drawing: Icon { text: sign.glyph; color: sign.ink }

        objectName: sign.menu === "" ? "" : `menu:${sign.menu}`
        width: sign.drawing.width
        height: sign.drawing.height
        Component.onCompleted: sign.drawing.parent = sign
        onVisibleChanged: {
            if (!sign.visible)
                root.leave(sign);
        }

        TapHandler {
            margin: 10
            onTapped: {
                root.hideTip();
                sign.press?.();
            }
        }
        MouseArea {
            anchors.fill: parent
            enabled: sign.altPress !== null
            acceptedButtons: Qt.RightButton
            onClicked: sign.altPress()
        }
        HoverHandler {
            margin: 10
            cursorShape: Qt.PointingHandCursor
            onHoveredChanged: {
                if (hovered) {
                    tip.at = sign.mapToItem(root.bar.ground, sign.width / 2, sign.height / 2);
                    root.under = sign;
                } else
                    root.leave(sign);
                if (sign.slot !== "")
                    root.bar.bus.emit("slot.soon", root.bar.screenNameKey, { slot: sign.slot, soon: hovered });
            }
        }
    }

    WatchSigns {
        id: watched

        services: root.services
    }

    component Watched: Sign {
        id: one

        required property var modelData
        readonly property var pictures: ({
                camera: "\u{F0567}", microphone: "\u{F036C}", talks: "\u{F036C}", unheard: "\u{F036D}",
                awake: "\u{F0176}", sleep: "\u{F0904}", off: "\u{F0425}", focus: "\u{F051B}", break: "\u{F03E4}",
                pointer: "\u{F01C0}", screen: "\u{F030C}"
            })

        visible: one.modelData.on
        slot: one.modelData.slot
        press: one.modelData.press ?? (() => root.bar.toggle(one.slot))
        altPress: one.modelData.page === "" ? null : () => root.services.session.openSettings(one.modelData.page)
        tip: one.modelData.tip
        lit: !one.modelData.idle

        Pile {
            spacing: 4
            Icon { text: one.pictures[one.modelData.picture]; color: one.modelData.picture === "talks" ? root.colours.danger : one.ink }
            SignText { visible: text !== ""; text: one.modelData.label }
        }
    }

    component SignText: Lb {
        color: root.colours.fg
        px: 10
    }

    Sign {
        visible: Boolean(root.services.widgets.engine)
        slot: "widgets"
        glyph: "\u{F072C}"
        tip: root.bar.tr("Widgets")
    }
    Sign {
        id: record

        readonly property var marks: root.services.capture.marks

        visible: root.bar.recording
        press: () => root.services.capture.stopMark()
        tip: `${root.bar.tr("Stop recording")} · ${root.services.capture.marksText}`

        Pile {
            spacing: 6
            Item {
                width: 12
                height: 12
                Rectangle { anchors.fill: parent; radius: root.under === record ? 2 : 6; color: root.colours.danger }
            }
            SignText {
                visible: !root.vert && text !== ""
                text: record.marks.length > 1 ? String(record.marks.length) : record.marks[0]?.time || record.marks[0]?.name || ""
            }
        }
    }
    Repeater { model: [...watched.uses, ...watched.goesOn]; Watched {} }
    Sign {
        id: eject

        readonly property var devices: root.services.devices

        function rows(): var {
            return [].concat(...eject.devices.drives.map((d, i) => [
                ...(i > 0 ? [{ type: "separator" }] : []),
                ...d.volumes.map(v => ({ text: `${root.bar.tr("Open %1").arg(eject.devices.title(v, d))}  ${eject.devices.size(v)}`, action: () => eject.devices.open(v.device) })),
                ...[eject.devices.limitText(d)].filter(t => t !== "").map(t => ({ text: t })),
                { text: eject.devices.ejecting === d.id ? root.bar.tr("Do not take it out yet") : root.bar.tr("Eject %1").arg(d.name), action: () => eject.devices.eject(d.id) }
            ]));
        }

        visible: eject.devices.drives.length > 0
        press: () => root.bar.openMenu(eject.mapToItem(root.bar.ground, 0, 0), eject.rows())
        glyph: "\u{F01EA}"
        tip: eject.devices.drives.map(d => d.name).join(" · ")
    }
    Sign {
        id: clipboard

        readonly property var past: root.services.clipboard

        function openHistory(menu: bool): void {
            const at = clipboard.mapToItem(null, clipboard.width / 2, clipboard.height / 2);
            const edge = root.bar.reservedSize + 8;
            clipboard.past.place = { x: root.vert ? edge : at.x, y: root.vert ? at.y : edge, side: root.bar.side, menu: menu };
            root.bar.toggle("clipboard");
        }

        visible: root.bar.options.get("clipboard") && Boolean(clipboard.past.available)
        press: () => clipboard.openHistory(false)
        altPress: () => clipboard.openHistory(true)
        glyph: "\u{F014C}"
        opacity: clipboard.past.paused ? 0.5 : 1
        tip: root.bar.tr(clipboard.past.paused ? "Clipboard history (paused)" : "Clipboard history")
    }
    Repeater { model: watched.keys; Watched {} }
    Sign {
        id: layout

        readonly property var layouts: root.services.layouts

        visible: layout.layouts.list.length > 1
        slot: "layouts"
        menu: "language"
        tip: layout.layouts.active?.name ?? root.bar.tr("Keyboard layout")

        Item {
            width: widest.width
            height: mark.height

            Column {
                id: widest

                opacity: 0

                Repeater {
                    model: layout.layouts.list

                    SignText {
                        required property var modelData

                        text: modelData.mark
                    }
                }
            }
            SignText { id: mark; anchors.horizontalCenter: parent.horizontalCenter; text: layout.layouts.active?.mark ?? ""; color: layout.ink }
        }
    }
    Sign {
        id: network

        readonly property var net: root.services.network
        readonly property bool connected: Boolean(network.net.connected)
        readonly property string other: {
            if (!network.connected)
                return network.net.airplane ? "\u{F001D}" : network.net.wifiEnabled && !network.net.wifiProblem ? "" : "\u{F0319}";
            return network.net.online === false ? "\u{F0A8D}" : network.net.type === "ethernet" ? "\u{F0200}" : "";
        }

        slot: "quickSettings"
        menu: "network"
        tip: network.connected && network.net.online !== false ? network.net.name : `${network.net.name || root.bar.tr("Network")} · ${network.net.internetText}`

        Item {
            id: waves

            readonly property color ink: network.connected ? root.colours.fg : root.colours.grey
            width: 20
            height: 18

            Icon { visible: network.other !== ""; anchors.centerIn: parent; text: network.other; color: waves.ink }
            Shape {
                anchors.fill: parent
                visible: network.other === ""
                ShapePath {
                    strokeColor: waves.ink; strokeWidth: 2.2; capStyle: ShapePath.RoundCap; fillColor: "transparent"
                    PathAngleArc { centerX: 10; centerY: 15; radiusX: 5.5; radiusY: 5.5; startAngle: 220; sweepAngle: 100 }
                }
                ShapePath {
                    strokeColor: network.connected && network.net.strength < 50 ? root.colours.mute : waves.ink; strokeWidth: 2.2; capStyle: ShapePath.RoundCap; fillColor: "transparent"
                    PathAngleArc { centerX: 10; centerY: 15; radiusX: 10.5; radiusY: 10.5; startAngle: 220; sweepAngle: 100 }
                }
                ShapePath {
                    strokeColor: network.net.wifiEnabled ? "transparent" : waves.ink; strokeWidth: 2.2; capStyle: ShapePath.RoundCap
                    startX: 3; startY: 2
                    PathLine { x: 17; y: 17 }
                }
                ShapePath {
                    strokeWidth: -1; fillColor: waves.ink
                    PathAngleArc { centerX: 10; centerY: 15; radiusX: 1.9; radiusY: 1.9; startAngle: 0; sweepAngle: 360 }
                }
            }
        }
    }
    Sign {
        id: bluetooth

        readonly property var near: root.services.bluetooth
        readonly property var names: bluetooth.near.enabled ? bluetooth.near.devices.filter(d => d.connected).map(d => d.name) : []

        visible: Boolean(bluetooth.near.available)
        slot: "quickSettings"
        glyph: bluetooth.near.enabled ? "\u{F00AF}" : "\u{F00B2}"
        lit: bluetooth.near.connectedCount > 0
        tip: bluetooth.names.join(" · ") || `${root.bar.tr("Bluetooth")} · ${root.bar.tr(bluetooth.near.enabled ? "Not connected" : "Off")}`
    }
    Sign {
        id: sound

        readonly property var audio: root.services.audio

        slot: "quickSettings"
        menu: "sound"
        tip: sound.audio.muted ? root.bar.tr("Muted") : `${root.bar.tr("Volume")} · ${Math.round(sound.audio.volume * 100)}%`

        Icon {
            text: sound.audio.muted ? "\u{F075F}" : "\u{F057E}"
            color: root.colours.fg
            Notch { anchors.margins: -10; onNotch: d => sound.audio.stepVolume(d * 0.05) }
            TapHandler { acceptedButtons: Qt.MiddleButton; onTapped: sound.audio.toggleMute() }
        }
    }
    Sign {
        id: notes

        readonly property var list: root.services.notifications
        readonly property int count: Number(notes.list.count ?? 0)
        readonly property string said: notes.count === 0 ? root.bar.tr("No notifications") : notes.count === 1 ? root.bar.tr("1 notification") : root.bar.tr("%1 notifications").arg(notes.count)

        slot: "notifications"
        menu: "bell"
        glyph: notes.list.dnd ? "\u{F009B}" : "\u{F009A}"
        lit: notes.count > 0
        tip: notes.list.dnd ? `${notes.said} · ${notes.list.quietText}` : notes.said
    }
    Sign {
        visible: root.power.hasBattery
        slot: "quickSettings"
        press: () => root.power.backup ? root.power.reserve.togglePanel(root.bar.screenNameKey, root.bar.side) : root.bar.toggle("quickSettings")
        menu: "battery"
        opensPower: !root.power.backup
        tip: root.power.backup ? [root.bar.tr("Backup power"), root.power.reserve.leftText, root.dims ? root.bar.tr("Wheel: brightness") : ""].filter(Boolean).join(" · ") : ""

        Item {
            width: cell.width
            height: cell.height

            Pile {
                id: cell

                spacing: 8
                Icon { visible: root.power.charging; text: "\u{F140B}"; color: root.colours.fg; font.pixelSize: 14 }
                Rectangle { visible: root.power.backup; width: 9; height: 9; radius: 4.5; color: root.colours.danger }
                Rectangle {
                    visible: !root.power.backup
                    width: root.vert ? 14 : 26
                    height: root.vert ? 26 : 14
                    radius: 7
                    color: "transparent"
                    border { width: 1.5; color: root.colours.grey }

                    Rectangle {
                        x: 3
                        y: parent.height - 3 - height
                        width: root.vert ? parent.width - 6 : (parent.width - 6) * root.power.charge
                        height: root.vert ? (parent.height - 6) * root.power.charge : parent.height - 6
                        radius: 4
                        color: root.power.low ? root.colours.danger : root.colours.fg
                    }
                }
                SignText {
                    width: Math.max(implicitWidth, full.implicitWidth)
                    horizontalAlignment: Text.AlignHCenter
                    text: root.power.backup ? root.power.reserve.shortText : Math.round(root.power.charge * 100)
                    color: root.power.backup ? root.colours.fg : root.colours.grey
                }
                SignText { id: full; visible: false; text: "100" }
            }
            Notch { anchors.margins: -10; onNotch: d => root.services.brightness.turn(root.bar.screenNameKey, d) }
        }
    }
    Sign {
        id: mode

        visible: Boolean(root.services.power.hasProfiles)
        press: () => root.power.setMode((root.power.mode + 1) % root.power.modes.length)
        menu: "battery"
        opensPower: true

        Item {
            width: 40
            height: 22

            ModeSteps {
                anchors.centerIn: parent
                count: root.power.modes.length
                reached: root.power.mode
                on: root.colours.fg
                off: root.colours.s3
            }
        }
    }
    Sign {
        slot: "power"
        glyph: "\u{F0425}"
        tip: root.bar.tr("Power")
    }
}
