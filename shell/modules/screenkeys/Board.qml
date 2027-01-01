// SPDX-License-Identifier: GPL-3.0-or-later
// From: https://github.com/end-4/dots-hyprland, onScreenKeyboard/{OnScreenKeyboard,OskContent}.qml (GPL-3.0). Its keys go through ydotool, a daemon
// that may write to every input device; ours through the virtual keyboard of Wayland.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import Caelestia.Keyboard
import qs.components
import qs.modules.look
import qs.services
import "keys.js" as Keys

Scope {
    id: root

    required property var services

    readonly property var layouts: root.services.layouts
    readonly property bool locked: root.services.session.locked
    readonly property bool asked: Boolean(root.services.polkit.active)
    readonly property bool secret: root.locked || root.asked
    readonly property bool barOutOfReach: root.secret && !ScreenKeys.open

    property bool fingers: false
    property bool realKeys: true
    readonly property bool byItself: root.fingers && !root.realKeys

    property string screenName: ""
    readonly property ShellScreen screen: Quickshell.screens.find(s => s.name === root.screenName) ?? Quickshell.screens[0] ?? null

    property var mods: ({})

    function place(): void {
        root.screenName = root.locked ? root.services.displays.main : Hypr.focusedMonitor?.name ?? "";
    }

    function look(): void {
        const noKeyboard = /power-button|sleep-button|lid-switch|video-bus|hotkeys|virtual-keyboard|ydotool|lan-mouse|pc-speaker/;
        Hypr.extras.batchRequest(["j/devices"], all => {
            root.fingers = (all.touch ?? []).length > 0;
            root.realKeys = (all.keyboards ?? []).some(k => !noKeyboard.test(k.name));
        });
    }

    function press(key: var): void {
        if (key.act === "hide")
            ScreenKeys.show(false);
        else if (key.act === "layout")
            root.layouts.step(1);
        else if (key.mod)
            root.mods = Keys.nextMods(root.mods, key.mod);
        else
            root.typeWithModsForAMoment(key);
    }

    function typeWithModsForAMoment(key: var): void {
        const held = Keys.codesOf(root.mods);
        const whole = ["ctrl", "alt", "super"].some(name => root.mods[name] > 0);
        root.strike(key.code, held);
        root.mods = Keys.afterKey(root.mods);
        if (whole || key.caps)
            again.stop();
        else
            again.begin(key.code, held);
    }

    function strike(code: int, held: var): void {
        held.forEach(mod => typist.press(mod));
        typist.press(code);
        typist.release(code);
        [...held].reverse().forEach(mod => typist.release(mod));
    }

    function makeRoom(): void {
        const height = ScreenKeys.open && !root.secret ? board.implicitHeight : 0;
        Hypr.extras.message(`eval require("hyprland.tools").room_for_keyboard(${height})`);
    }

    Component.onCompleted: {
        root.place();
        root.look();
    }
    Component.onDestruction: ScreenKeys.window = null
    onSecretChanged: {
        again.stop();
        root.place();
    }

    VirtualKeyboard {
        id: typist

        layout: root.layouts.active?.layout ?? "us"
        variant: root.layouts.active?.variant ?? ""
        watching: root.byItself
        onFieldActiveChanged: fromFieldToField.restart()
        onLabelsChanged: again.stop()
    }

    Timer {
        id: again

        readonly property int ticksBefore: 10
        property int ticks: 0
        property int code: 0
        property var held: []

        function begin(code: int, held: var): void {
            again.code = code;
            again.held = held;
            again.ticks = 0;
            again.restart();
        }

        interval: 40
        repeat: true
        onTriggered: {
            again.ticks++;
            if (again.ticks >= again.ticksBefore)
                root.strike(again.code, again.held);
        }
    }

    Timer {
        id: fromFieldToField

        interval: 150
        onTriggered: ScreenKeys.fieldTouched(typist.fieldActive)
    }

    Connections {
        target: ScreenKeys

        function onOpenChanged(): void {
            if (ScreenKeys.open)
                root.place();
            again.stop();
            typist.releaseAll();
            root.mods = ({});
            Qt.callLater(root.makeRoom);
        }
    }

    Connections {
        target: Hyprland

        function onRawEvent(event: HyprlandEvent): void {
            if (event.name === "activelayout" || event.name === "configreloaded")
                Qt.callLater(root.look);
            else if (event.name === "activewindowv2" && ScreenKeys.open)
                root.makeRoom();
        }
    }

    // qmllint disable uncreatable-type
    PanelWindow {
        // qmllint enable uncreatable-type
        id: board

        readonly property real gap: 5
        readonly property real unit: Math.min(74, (board.width - 16) / Keys.UNITS)
        readonly property real keyHeight: Math.max(34, Math.min(54, unit * 0.85, (root.screen?.height ?? 1080) * 0.4 / 5))

        screen: root.screen
        visible: ScreenKeys.open
        color: Look.bg
        implicitHeight: Math.round(5 * (board.keyHeight + board.gap) + 16)
        exclusiveZone: root.locked ? -1 : board.implicitHeight
        onVisibleChanged: ScreenKeys.window = board.visible ? board : null

        WlrLayershell.namespace: "muda-screen-keyboard"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

        anchors {
            bottom: true
            left: true
            right: true
        }

        Column {
            anchors.centerIn: parent
            spacing: board.gap

            Repeater {
                model: ScreenKeys.open ? Keys.rowsFor(typist.labels) : []

                Row {
                    id: line

                    required property var modelData

                    spacing: board.gap

                    Repeater {
                        model: line.modelData

                        Key {
                            id: key

                            required property var modelData
                            readonly property int hold: root.mods[key.modelData.mod] ?? 0

                            width: key.modelData.width * board.unit - board.gap
                            height: board.keyHeight
                            icon: key.modelData.icon ?? ""
                            text: key.modelData.text ?? (key.modelData.act === "layout" ? root.layouts.active?.mark ?? "" : key.modelData.space ? "" : Keys.label(typist.labels[key.modelData.code], root.mods.shift > 0, root.mods.altgr > 0, typist.capsLock))
                            lit: key.hold > 0 || Boolean(key.modelData.caps && typist.capsLock)
                            held: key.hold === 2
                            still: root.secret
                            onPressed: root.press(key.modelData)
                            onReleased: {
                                if (key.modelData.code === again.code)
                                    again.stop();
                            }
                        }
                    }
                }
            }
        }
    }

    // qmllint disable uncreatable-type
    PanelWindow {
        // qmllint enable uncreatable-type
        screen: root.screen
        visible: root.barOutOfReach
        color: "transparent"
        implicitWidth: 48
        implicitHeight: 48
        exclusiveZone: 0

        WlrLayershell.namespace: "muda-screen-keyboard-sign"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

        anchors {
            bottom: true
            left: true
        }
        margins {
            bottom: 16
            left: 16
        }

        Key {
            anchors.fill: parent
            color: Look.bg
            icon: "keyboard"
            onReleased: ScreenKeys.show(true)
        }
    }
}
