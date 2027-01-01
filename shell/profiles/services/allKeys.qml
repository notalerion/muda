// SPDX-License-Identifier: GPL-3.0-or-later
// A window that has all keys, so that no shortcut of this computer answers: said once, with the way out (hypr/hyprland/all_keys.lua).
// From: fullScreens.qml
import QtQuick
import Quickshell
import Caelestia.I18n
import qs.services
import qs.utils

Scope {
    id: root

    required property var shortcuts

    // { screen, line, more }, null while nothing is said
    readonly property alias sign: saying.shown

    function give(address: string, on: bool): void {
        Hypr.extras.message(`eval require("hyprland.all_keys").give(${Hypr.luaString(address)}, ${on})`);
    }

    function signOf(said: var): var {
        const taken = said.state === "taken";
        const key = root.shortcuts.parts(said.key).join(" + ");
        const ways = {
            taken: Tr.tr("Press %1 to use the shortcuts of this computer"),
            ledout: Tr.tr("Press %1 to give the keys back to the window")
        };
        return {
            screen: said.screen,
            line: taken ? Tr.tr("This window has all keys") : Tr.tr("The shortcuts of this computer work again"),
            more: key === "" ? "" : ways[said.state]?.arg(key) ?? ""
        };
    }

    Moment {
        id: saying

        none: null
        interval: 4000
    }

    Connections {
        target: Hypr

        function onTold(topic: string, text: string): void {
            if (topic === "allkeys")
                saying.show(root.signOf(JSON.parse(text)));
        }
    }
}
