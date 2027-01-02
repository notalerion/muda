// SPDX-License-Identifier: GPL-3.0-or-later
// The sounds of the system: one place that plays them, from the set the style names. Several at once are one, the most important.
// New: looked at canberra-gtk-play and libcanberra (no volume for a set, not in the image); pw-play plays, sounds.py finds the files.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia.I18n
import qs.utils

Scope {
    id: root

    // Names of sets, the first that has a sound gives it; freedesktop comes last by itself
    property var sets: []
    // The folder with the sets of Muda
    readonly property string folder: Quickshell.shellPath("assets/sounds")
    readonly property string soundScript: Qt.resolvedUrl("sounds.py").toString().replace(/^file:\/\//, "")
    function askHelper(args: var, done: var): void {
        helper.call(["-c", 'p=$1; s=$2; shift 2; if [ -x "$p" ]; then BLOOD_THREADS=1 exec "$p" sounds "$@"; fi; exec python3 "$s" "$@"', "sh", Paths.pulse, root.soundScript, ...args], done, null);
    }
    property bool hasOutput: false
    // Do not disturb, a full screen program, a microphone in use
    property var quiet: event => false
    property var microphoneInUse: () => false

    // The user's choices, kept in sounds.json
    readonly property bool on: kept.values.on
    readonly property var off: kept.values.off

    // The most important first
    readonly property var order: ["battery", "unplugged", "plugged", "added", "removed", "picture", "login", "notice"]
    // For the settings: [{ id, text, on }]
    readonly property var events: [
        { id: "notice", text: Tr.tr("Notifications") },
        { id: "login", text: Tr.tr("Signing in") },
        { id: "plugged", text: Tr.tr("Charger plugged in") },
        { id: "unplugged", text: Tr.tr("Charger unplugged") },
        { id: "added", text: Tr.tr("Drive plugged in") },
        { id: "removed", text: Tr.tr("Drive removed") },
        { id: "battery", text: Tr.tr("Battery is low") },
        { id: "picture", text: Tr.tr("Screenshot taken") }
    ].map(e => Object.assign(e, { on: !root.off.includes(e.id) }))

    readonly property string wanted: JSON.stringify(root.sets)
    property string foundFor: ""
    property var files: ({})
    property string next: ""
    property string last: ""
    property bool loginWaits: false

    function rank(event: string): int {
        const at = root.order.indexOf(event);
        return at < 0 ? root.order.length : at;
    }

    function setOn(on: bool): void {
        kept.change({ on });
    }

    function setEvent(id: string, on: bool): void {
        kept.change({ off: [...root.off.filter(e => e !== id), ...(on ? [] : [id])] });
    }

    function play(event: string, throughQuiet = false): void {
        const silent = throughQuiet ? root.microphoneInUse() : root.quiet(event);
        if (!root.on || root.off.includes(event) || !root.hasOutput || silent)
            return;
        if (one.elapsedMs() < 1500 && root.rank(event) >= root.rank(root.last))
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
            root.askHelper(["find", root.folder, ...root.sets], said => {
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

    ElapsedTimer {
        id: one
    }

    Timer {
        id: signIn

        property bool asked: false

        interval: signIn.asked ? 10000 : 1500
        running: kept.settled
        onTriggered: {
            if (signIn.asked) {
                root.loginWaits = false;
                return;
            }
            const asked = root.wanted;
            root.askHelper(["first", root.folder, ...root.sets], said => {
                if (said.files && asked === root.wanted) {
                    root.files = said.files;
                    root.foundFor = asked;
                }
                root.loginWaits = Boolean(said.first);
                root.signedIn();
                signIn.asked = true;
                signIn.start();
            }, null);
        }
    }

    HelperProcess {
        id: helper

        script: "sh"
    }

    Process {
        id: player
    }

    Kept {
        id: kept

        name: "sounds"
        standards: ({ on: true, off: [] })
    }
}
