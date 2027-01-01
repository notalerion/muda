// SPDX-License-Identifier: GPL-3.0-or-later
// Hold a key to talk: a muted microphone is open while the key is down (hypr/hyprland/keybinds.lua, "hold-to-talk").
// New: looked at the push to talk of Mumble and OBS, each for itself only. Hyprland reports a global shortcut as let go also when
// its keyboard is pulled out or the bind is taken away: invokeReleaseCallbacks, https://github.com/hyprwm/Hyprland/blob/v0.57.2/src/keybinds/Manager.cpp
import QtQuick
import Quickshell
import Caelestia.I18n
import Caelestia.Services
import qs.components.misc
import qs.services
import qs.utils

Scope {
    id: root

    readonly property int longestHold: 120000

    property bool held: false
    property bool mutesNext: false
    readonly property string inUse: Audio.source?.name ?? ""
    // Names of microphones that have to be muted again, in a file: a crash while the key is down does not leave one open
    readonly property var owed: kept.values.owed
    readonly property var nodes: root.owed.map(name => [Audio.source, ...Audio.sources].find(n => n?.name === name && n.ready && n.audio)).filter(Boolean)
    readonly property bool open: root.held && !Audio.sourceMuted
    readonly property bool changesMute: root.held || root.nodes.length > 0
    readonly property string sentence: root.open ? Tr.tr("The microphone is open while you hold the key") : ""

    function owe(name: string): void {
        if (!root.owed.includes(name))
            kept.change({ owed: [...root.owed, name] });
    }

    function press(): void {
        if (root.held || SessionManager.locked || root.inUse === "" || !Audio.sourceMuted)
            return;
        root.held = true;
        clock.restart();
        root.owe(root.inUse);
        Audio.setStreamMuted(Audio.source, false);
    }

    function letGo(): void {
        root.held = false;
        clock.stop();
        root.close();
    }

    function close(): void {
        if (root.held || root.nodes.length === 0)
            return;
        root.nodes.forEach(n => Audio.setStreamMuted(n, true));
        clock.restart();
    }

    onNodesChanged: root.close()
    onInUseChanged: {
        if (root.held) {
            root.mutesNext = true;
            root.letGo();
        }
        if (root.mutesNext && root.inUse !== "") {
            root.mutesNext = false;
            root.owe(root.inUse);
        }
    }

    CustomShortcut {
        name: "holdToTalk"
        description: "Microphone open while held"
        onPressed: root.press()
        onReleased: root.letGo()
    }

    // WirePlumber brings the stored mute after the device: https://gitlab.freedesktop.org/pipewire/wireplumber/-/blob/0.5.21/src/scripts/device/apply-routes.lua
    Timer {
        id: clock

        interval: root.held ? root.longestHold : 1000
        onTriggered: {
            if (root.held)
                return root.letGo();
            if (root.nodes.some(n => !n.audio.muted))
                return root.close();
            const muted = root.nodes.map(n => n.name);
            kept.change({ owed: root.owed.filter(name => !muted.includes(name)) });
        }
    }

    Connections {
        target: SessionManager

        function onLockedChanged(): void {
            root.letGo();
        }

        function onAboutToSleep(): void {
            root.letGo();
        }
    }

    Connections {
        target: Hypr

        function onConfigReloaded(): void {
            root.letGo();
        }
    }

    Kept {
        id: kept

        name: "hold-to-talk"
        standards: ({ owed: [] })
    }
}
