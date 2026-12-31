// SPDX-License-Identifier: GPL-3.0-or-later
// The sounds of the system: one place that plays them, from the set the style names. Several at once are one, the most important.
// New: looked at canberra-gtk-play and libcanberra (no volume for a set, not in the image); pw-play plays, sounds.py finds the files.
// Same file in shell/profiles/services and prototype/profiles/services.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io

Scope {
    id: root

    property var tr: text => text
    // Names of sets, the first that has a sound gives it; freedesktop comes last by itself
    property var sets: []
    // The folder with the sets of Muda
    property string folder: ""
    property bool hasOutput: false
    // Do not disturb, a full screen program, a microphone in use
    property var quiet: () => false

    // The user's choices, kept in sounds.json
    property bool on: true
    property var off: []

    // The most important first
    readonly property var order: ["battery", "unplugged", "plugged", "added", "removed", "picture", "login", "notice"]
    // For the settings: [{ id, text, on }]
    readonly property var events: [
        { id: "notice", text: root.tr("Notifications") },
        { id: "login", text: root.tr("Signing in") },
        { id: "plugged", text: root.tr("Charger plugged in") },
        { id: "unplugged", text: root.tr("Charger unplugged") },
        { id: "added", text: root.tr("Drive plugged in") },
        { id: "removed", text: root.tr("Drive removed") },
        { id: "battery", text: root.tr("Battery is low") },
        { id: "picture", text: root.tr("Screenshot taken") }
    ].map(e => Object.assign(e, { on: !root.off.includes(e.id) }))

    readonly property string wanted: JSON.stringify(root.sets)
    property string foundFor: ""
    property var files: ({})
    property string next: ""
    property string last: ""
    property bool loaded: false
    property bool loginWaits: false

    function rank(event: string): int {
        const at = root.order.indexOf(event);
        return at < 0 ? root.order.length : at;
    }

    function setOn(on: bool): void {
        root.on = on;
        root.save();
    }

    function setEvent(id: string, on: bool): void {
        root.off = on ? root.off.filter(e => e !== id) : [...root.off.filter(e => e !== id), id];
        root.save();
    }

    function save(): void {
        choices.setText(JSON.stringify({ version: 1, on: root.on, off: root.off }, null, 2));
    }

    function play(event: string): void {
        if (!root.on || root.off.includes(event) || !root.hasOutput || root.quiet())
            return;
        if (one.running && root.rank(event) >= root.rank(root.last))
            return;
        root.last = event;
        root.next = event;
        one.restart();
        gather.restart();
    }

    function start(): void {
        if (root.next === "")
            return;
        if (root.foundFor !== root.wanted) {
            const asked = root.wanted;
            helper.call(["find", root.folder, ...root.sets], said => {
                root.files = said.files ?? {};
                root.foundFor = asked;
                root.start();
            }, null);
            return;
        }
        const sound = root.files[root.next];
        root.next = "";
        if (!sound)
            return;
        player.running = false;
        player.command = ["timeout", "8", "pw-play", "--media-role", "Notification", "--volume", String(sound.volume), sound.file];
        player.running = true;
    }

    function signedIn(): void {
        if (!root.loginWaits || !root.hasOutput)
            return;
        root.loginWaits = false;
        root.play("login");
    }

    onHasOutputChanged: root.signedIn()

    Timer {
        id: gather

        interval: 200
        onTriggered: root.start()
    }

    Timer {
        id: one

        interval: 1500
    }

    Timer {
        interval: 1500
        running: root.loaded
        onTriggered: helper.call(["first"], said => {
            root.loginWaits = Boolean(said.first);
            root.signedIn();
            giveUp.start();
        }, null)
    }

    Timer {
        id: giveUp

        interval: 10000
        onTriggered: root.loginWaits = false
    }

    HelperProcess {
        id: helper

        script: "sounds.py"
    }

    Process {
        id: player
    }

    FileView {
        id: choices

        path: `${Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state"}/muda/sounds.json`
        atomicWrites: true
        printErrors: false
        onLoaded: {
            try {
                const kept = JSON.parse(text());
                root.on = kept.on !== false;
                root.off = Array.isArray(kept.off) ? kept.off.map(String) : [];
            } catch (e) {}
            root.loaded = true;
        }
        onLoadFailed: root.loaded = true
    }
}
