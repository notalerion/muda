// SPDX-License-Identifier: GPL-3.0-or-later
// Windows in sight that fill the screen by a key of ours (hypr/hyprland/full_screen.lua), and the way out of it.
// New: looked at Notifs.fullScreens, which knows every full screen, also one a program asked for itself
import QtQuick
import Quickshell
import qs.services
import qs.utils

Scope {
    id: root

    required property var shortcuts

    // [{ screen, address, plays }]
    property var list: []
    readonly property alias begun: saying.shown
    property string key: ""

    function on(screenName: string): var {
        return root.list.find(w => w.screen === screenName) ?? null;
    }

    function leave(address: string): void {
        root.hypr(`leave(${Hypr.luaString(address)})`);
    }

    function hypr(call: string): void {
        Hypr.extras.message(`eval require("hyprland.full_screen").${call}`);
    }

    Component.onCompleted: root.hypr("tell_again()")

    Moment {
        id: saying

        interval: 4000
    }

    Connections {
        target: Hypr

        function onTold(topic: string, text: string): void {
            if (topic === "fullscreens") {
                root.list = JSON.parse(text);
            } else if (topic === "fullscreenbegins") {
                const [address, key] = text.split(">>");
                root.key = root.shortcuts.parts(key).join(" + ");
                saying.show(address);
            }
        }

        function onConfigReloaded(): void {
            root.hypr("tell_again()");
        }
    }
}
