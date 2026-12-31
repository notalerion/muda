// SPDX-License-Identifier: GPL-3.0-or-later
// Mouse, touchpad, typing and pen. Kept in STATE/muda/input.json and set live in Hyprland;
// hypr/hyprland/input_kept.lua does both, here and at login. Only what the user changed is kept.
// Same file in shell/profiles/services and prototype/profiles/services.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io

Scope {
    id: root

    readonly property var usual: ({
            speed: 0, precision: true, leftHanded: false, naturalScroll: false, scrollSpeed: 1, doubleClick: 400,
            touchpad: true, touchpadSpeed: 0, touchpadNatural: true, touchpadScroll: 0.3, tapClick: true, tapDrag: true,
            twoFingerRight: true, typingOff: true, threeFingers: "nothing", fourFingers: "desktops",
            repeatDelay: 250, repeatRate: 35, numLock: false,
            penLeft: false, penRelative: false, penScreen: ""
        })
    // What the user changed, and the names of the touchpads for the login: they may not be there yet then
    property var kept: ({})
    readonly property var values: Object.assign({}, root.usual, root.sideways, root.kept)
    // The swipes that hold, from touch.qml
    property var swipes: ({})
    readonly property var sideways: {
        const said = name => root.swipes[name] === "none" ? "nothing" : root.swipes[name];
        return { threeFingers: said("3side") ?? root.usual.threeFingers, fourFingers: said("4side") ?? root.usual.fourFingers };
    }

    // What is plugged in: [names], known after look()
    property var mice: []
    property var touchpads: []
    property var pens: []

    function look(): void {
        devices.running = true;
    }

    function set(key: string, value: var): void {
        if (!(key in root.usual) || typeof value !== typeof root.usual[key])
            return;
        root.kept = Object.assign({}, root.kept, { [key]: value }, root.touchpads.length > 0 ? { touchpads: root.touchpads } : {});
        settings.setText(JSON.stringify(root.kept));
        soon.changed = [...soon.changed, key];
        soon.restart();
    }

    // A slider sends many values
    Timer {
        id: soon

        property var changed: []

        interval: 120
        onTriggered: {
            // Programs, not the compositor, count a double click: tell Qt and GTK
            const changed = soon.changed;
            soon.changed = [];
            if (changed.includes("doubleClick")) {
                const ms = String(root.values.doubleClick);
                Quickshell.execDetached(["sh", "-c", "command -v kwriteconfig6 >/dev/null && kwriteconfig6 --file kdeglobals --group KDE --key DoubleClickInterval \"$1\"; command -v gsettings >/dev/null && gsettings set org.gnome.desktop.peripherals.mouse double-click \"$1\"", "sh", ms]);
            }
            if (changed.every(k => k === "doubleClick"))
                return;
            // Not Qt.resolvedUrl: outside the folder of the shell that leads nowhere (qrc:/qs-blackhole)
            const file = `${String(Quickshell.env("MUDA_MODULES_ROOT") || "") || Quickshell.shellPath("../modules")}/../hypr/hyprland/input_kept.lua`;
            Quickshell.execDetached(["hyprctl", "eval", `dofile(${JSON.stringify(file)}).apply(${JSON.stringify(JSON.stringify(root.kept))})`]);
        }
    }

    Process {
        id: devices

        command: ["hyprctl", "-j", "devices"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const all = JSON.parse(text);
                    const names = (all.mice ?? []).map(m => m.name);
                    root.touchpads = names.filter(n => /touchpad|trackpad/i.test(n));
                    root.mice = names.filter(n => !/touchpad|trackpad/i.test(n));
                    root.pens = (all.tablets ?? []).map(t => t.name).filter(Boolean);
                } catch (e) {}
            }
        }
    }

    FileView {
        id: settings

        path: `${Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state"}/muda/input.json`
        atomicWrites: true
        printErrors: false
        onLoaded: {
            try {
                const kept = JSON.parse(text());
                if (kept && typeof kept === "object")
                    root.kept = kept;
            } catch (e) {}
        }
    }
}
