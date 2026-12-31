// SPDX-License-Identifier: GPL-3.0-or-later
// A panel under the fingers: hypr/hyprland/touch.lua says how far they are, the part of the style draws it.
// "muda-shell>>follow>>SLOT>>start", then 0 to 100, then "go" or "back". The part hears "SLOT.follow" on the bus with
// { at: 0 to 1 } and { settle: true }: from where it is, all the way open. A part that does not listen just opens and closes.
import QtQuick
import Quickshell
import qs.services

Scope {
    id: root

    required property var services
    required property var bus
    required property var provides

    property string slot: ""
    property string screenName: ""
    property bool wasOpen: false

    function close(): void {
        for (const name of [root.screenName, ""]) {
            if (root.bus.isOpen(root.slot, name))
                root.bus.close(root.slot, name);
        }
    }

    function start(slot: string): void {
        root.slot = root.provides(slot) && !root.services.session.locked ? slot : "";
        if (root.slot === "")
            return;
        root.screenName = Hypr.focusedMonitor?.name ?? "";
        root.wasOpen = root.bus.isOpen(slot, root.screenName) || root.bus.isOpen(slot, "");
        if (!root.wasOpen)
            root.bus.open(slot, root.screenName);
    }

    function end(there: bool): void {
        if (there !== root.wasOpen)
            root.bus.emit(`${root.slot}.follow`, root.screenName, { settle: true });
        else
            root.close();
        root.slot = "";
    }

    Connections {
        target: Hypr

        function onTold(topic: string, text: string): void {
            const [slot, step] = text.split(">>");
            if (topic !== "follow")
                return;
            if (step === "start")
                root.start(slot);
            else if (slot !== root.slot)
                return;
            else if (step === "go" || step === "back")
                root.end(step === "go");
            else
                root.bus.emit(`${root.slot}.follow`, root.screenName, { at: root.wasOpen ? 1 - Number(step) / 100 : Number(step) / 100 });
        }
    }
}
