// SPDX-License-Identifier: GPL-3.0-or-later
// From: upstream/glyph-rice/config/quickshell/glyph/power/Power.qml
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

    property int sel: 0
    property bool counted: false

    readonly property bool surfaceReady: true
    readonly property bool mustMap: false
    readonly property string surfaceNamespace: WlrLayershell.namespace
    readonly property int reportedExclusiveZone: 0
    readonly property string screenNameKey: root.screen?.name ?? ""
    readonly property var session: root.services.session
    readonly property var uptime: root.parseUptime(String(root.services.system?.uptime ?? ""))
    readonly property int windows: root.services.wm?.toplevels?.length ?? 0

    readonly property var items: [
        { label: root.tr("LOCK"), run: () => root.session.lock() },
        ...(root.session.canSuspend === false ? [] : [{ label: root.tr("SLEEP"), run: () => root.session.suspend() }]),
        { label: root.tr("SHUT DOWN"), run: () => root.session.poweroff() },
        { label: root.tr("REBOOT"), run: () => root.session.reboot() },
        { label: root.tr("LOG OUT"), run: () => root.session.logout() },
        ...(root.session.canSwitchUser ? [{ label: root.tr("SWITCH USER"), run: () => root.session.switchUser() }] : []),
        { label: root.tr("TASK MANAGER"), run: () => root.session.execApp("taskManager") }
    ]

    function tr(text: string): string {
        return root.services.i18n?.tr(text) ?? text;
    }

    function close(): void {
        if (root.bus.isOpen("power", ""))
            root.bus.close("power", "");
        root.bus.close("power", root.screenNameKey);
    }

    function accept(): void {
        if (!root.open)
            return;
        const item = root.items[root.sel];
        root.close();
        item.run();
    }

    function step(by: int): void {
        root.sel = (root.sel + by + root.items.length) % root.items.length;
    }

    function count(on: bool): void {
        if (on === root.counted)
            return;
        root.counted = on;
        root.services.system?.setUptimeActive(on);
    }

    function move(): void {
        Motion.services = root.services;
        if (root.open && root.committed)
            motion.open();
        else
            motion.close();
    }

    function parseUptime(raw: string): var {
        const s = raw.trim();
        if (s === "")
            return { display: "0:00", fraction: 0.0 };

        let totalMinutes = 0;
        const colon = /^(\d+):(\d{1,2})/.exec(s);
        if (colon) {
            totalMinutes = parseInt(colon[1], 10) * 60 + parseInt(colon[2], 10);
        } else if (/^\d+$/.test(s)) {
            totalMinutes = Math.floor(parseInt(s, 10) / 60);
        } else {
            const dMatch = /(\d+)\s*d/i.exec(s);
            const hMatch = /(\d+)\s*h/i.exec(s);
            const mMatch = /(\d+)\s*m/i.exec(s);
            if (dMatch || hMatch || mMatch) {
                totalMinutes = (dMatch ? parseInt(dMatch[1], 10) * 1440 : 0)
                    + (hMatch ? parseInt(hMatch[1], 10) * 60 : 0)
                    + (mMatch ? parseInt(mMatch[1], 10) : 0);
            }
        }

        const hours = Math.floor(totalMinutes / 60);
        const mins = totalMinutes % 60;
        const mm = mins < 10 ? ("0" + mins) : String(mins);
        return {
            display: `${hours}:${mm}`,
            fraction: Math.max(0, Math.min(1, totalMinutes / 360))
        };
    }

    visible: root.committed && (root.open || motion.running)
    onOpenChanged: root.move()
    onCommittedChanged: root.move()
    onItemsChanged: root.sel = Math.min(root.sel, root.items.length - 1)
    onVisibleChanged: {
        root.count(root.visible);
        if (root.visible) {
            root.sel = 0;
            stage.forceActiveFocus();
        }
    }
    Component.onCompleted: {
        root.move();
        root.count(root.visible);
    }
    Component.onDestruction: root.count(false)

    color: "transparent"
    anchors { top: true; bottom: true; left: true; right: true }
    WlrLayershell.namespace: "muda-proto-power-nothing"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.exclusionMode: ExclusionMode.Ignore
    WlrLayershell.keyboardFocus: root.open && root.visible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    Skin {
        tokens: root.tokens
        services: root.services
    }

    PanelMotion {
        id: motion
    }

    Rectangle {
        anchors.fill: parent
        color: Theme.fade(Theme.bg, 0.96)
        opacity: motion.fade

        MouseArea {
            anchors.fill: parent
            onClicked: root.close()
        }
    }

    Stage {
        id: stage

        readonly property bool upright: stage.height > stage.width
        readonly property real start: stage.upright ? 90 : 240

        screen: root.screen
        opacity: motion.fade
        enabled: root.open
        focus: true
        Keys.onPressed: event => {
            const key = event.key;
            if ([Qt.Key_Up, Qt.Key_K, Qt.Key_Backtab].includes(key))
                root.step(-1);
            else if ([Qt.Key_Down, Qt.Key_J, Qt.Key_Tab].includes(key))
                root.step(1);
            else if (key === Qt.Key_Home || key === Qt.Key_End)
                root.sel = key === Qt.Key_Home ? 0 : root.items.length - 1;
            else if ([Qt.Key_Return, Qt.Key_Enter, Qt.Key_Space].includes(key))
                root.accept();
            else if (key === Qt.Key_Escape)
                root.close();
            else
                return;
            event.accepted = true;
        }

        Column {
            id: list

            readonly property real room: (stage.upright ? stage.width - 60 : dial.x - 60) - stage.start - 60

            x: stage.start
            y: stage.upright ? 200 : (stage.height - height) / 2
            spacing: 26

            Repeater {
                model: root.items

                Row {
                    id: item

                    required property var modelData
                    required property int index
                    readonly property bool on: root.sel === item.index

                    spacing: 30

                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: item.on
                        width: 30
                        height: 30
                        radius: 15
                        color: Theme.accent
                    }

                    Item {
                        width: word.implicitWidth * word.scale
                        height: item.on ? 150 : 62

                        Behavior on height { NumberAnimation { duration: Theme.t; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.glide } }

                        Num {
                            id: word

                            anchors.verticalCenter: parent.verticalCenter
                            text: item.modelData.label
                            font.pixelSize: 168
                            transformOrigin: Item.Left
                            scale: Math.min(list.room / Math.max(1, word.implicitWidth), item.on ? 1 : 66 / 168)
                            color: item.on ? Theme.fg : Theme.grey

                            Behavior on scale { NumberAnimation { duration: Theme.t; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.glide } }
                            Behavior on color { ColorAnimation { duration: Theme.t } }
                        }

                        MouseArea {
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onPositionChanged: root.sel = item.index
                            onClicked: {
                                root.sel = item.index;
                                root.accept();
                            }
                        }
                    }
                }
            }
        }

        Item {
            id: dial

            x: stage.upright ? (stage.width - width) / 2 : stage.width - 200 - 460
            y: stage.upright ? stage.height - height - 220 : (stage.height - height) / 2
            width: 460
            height: 460

            Ring {
                anchors.fill: parent
                n: 60
                dot: 10
                f: root.uptime.fraction
            }

            Column {
                anchors.centerIn: parent

                Lb {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: root.tr("uptime")
                }

                Num {
                    anchors.horizontalCenter: parent.horizontalCenter
                    topPadding: lead + 10
                    bottomPadding: lead + 10
                    text: root.uptime.display
                    font.pixelSize: root.uptime.display.length > 5 ? 84 : 110
                }

                Lb {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: root.windows === 1 ? root.tr("1 window open") : `${root.windows} ${root.tr("windows open")}`
                }
            }
        }

        Row {
            x: stage.start
            anchors { bottom: parent.bottom; bottomMargin: 70 }
            spacing: 34

            Lb { text: `↑↓ ${root.tr("select")}` }
            Lb { text: `↵ ${root.tr("confirm")}` }
            Lb { text: `esc ${root.tr("cancel")}` }
        }
    }
}
