// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at Quickshell.Hyprland, whose service hears every event of Hyprland for as long as the program is open
import QtQuick
import Quickshell

QtObject {
    id: root

    function tell(lua: string): void {
        Quickshell.execDetached(["hyprctl", "eval", lua]);
    }

    function maximize(): void {
        root.tell("hl.dispatch(hl.dsp.window.fullscreen({ mode = 'maximized' }))");
    }

    function minimize(): void {
        root.tell("require('hyprland.minimize').minimize()");
    }

    function pin(on: bool): void {
        root.tell(`hl.dispatch(hl.dsp.window.pin({ action = '${on ? "on" : "off"}' }))`);
    }

    function openSettings(page: string): void {
        root.tell(`hl.dispatch(hl.dsp.event("muda-shell>>settings>>${page}"))`);
    }
}
