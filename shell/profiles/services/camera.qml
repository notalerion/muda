// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at gamepads.qml (a test that is held by its page) and at the camera page of Windows 11.
// Which cameras there are and which one shows its picture (camera.py). The picture itself is CameraPicture.qml of the page:
// Qt opens the camera there, only after a press. Read while a page holds it.
import QtQuick
import Quickshell
import Caelestia.I18n
import Caelestia.Services
import qs.utils

Scope {
    id: root

    // [{ kind, app }] of the privacy service: who uses a camera now
    property var using: []
    property var nameOf: app => app
    // Reads `using` anew
    property var lookWho: () => {}

    property var cameras: []
    property bool known: false
    property bool denied: false
    property string chosen: ""
    // The one that is on, "" for none
    property string watching: ""
    property bool covered: false
    property string error: ""
    // What Qt said, until it is known who has the camera
    property string refused: ""
    property string key: ""
    property int holders: 0
    readonly property bool locked: SessionManager.locked
    readonly property var choices: root.cameras.map(c => ({ text: c.name, value: c.id }))
    readonly property string shown: (root.cameras.find(c => c.id === root.chosen) ?? root.cameras[0])?.id ?? ""

    onLockedChanged: {
        if (root.locked)
            root.stop();
    }
    onUsingChanged: {
        if (root.refused !== "")
            root.error = root.whyNot(root.refused);
        root.refused = "";
        root.refresh();
    }

    function hold(on: bool): void {
        root.holders = Math.max(0, root.holders + (on ? 1 : -1));
        if (on) {
            root.refresh();
            return;
        }
        if (root.holders === 0) {
            root.stop();
            root.refused = "";
            root.error = "";
        }
    }

    function refresh(): void {
        if (root.holders > 0)
            finder.call(["list", root.key], root.take, null);
    }

    function take(said: var): void {
        if (said.same)
            return;
        root.known = said.ok;
        if (!said.ok) {
            root.error = said.error;
            return;
        }
        root.key = said.key;
        root.cameras = said.cameras;
        root.denied = said.denied;
        if (root.watching === "" || root.cameras.some(c => c.id === root.watching))
            return;
        root.stop();
        root.error = Tr.tr("The camera is not connected any more.");
    }

    function watch(id: string): void {
        if (id === "" || root.locked || root.holders === 0)
            return;
        coverer.stop();
        root.refused = "";
        root.error = "";
        root.covered = false;
        root.chosen = id;
        root.watching = id;
        forgotten.restart();
        coverer.call(["covered", id], null, said => root.covered = said.covered === true);
    }

    function stop(): void {
        if (root.watching === "")
            return;
        root.watching = "";
        forgotten.stop();
        root.covered = false;
        coverer.stop();
        Broom.sweep();
    }

    function whyNot(said: string): string {
        if (!said.includes("in use"))
            return Tr.tr("The camera does not start: %1").arg(said);
        // scrcpy fills the camera of a phone, it does not take one
        const others = root.using.filter(u => u.kind === "camera" && !["muda-settings", "scrcpy"].includes(u.app)).map(u => root.nameOf(u.app));
        return others.length === 0 ? Tr.tr("Another program is using the camera. Close it there, then try again.") : Tr.tr("%1 is using the camera. Close it there, then try again.").arg([...new Set(others)].join(", "));
    }

    function failed(said: string): void {
        if (root.watching === "")
            return;
        root.stop();
        root.error = root.whyNot(said);
        root.refused = said;
        root.lookWho();
    }

    function missed(): void {
        root.stop();
        root.error = Tr.tr("This camera gives no picture here yet. Wait a moment, then try again.");
    }

    Connections {
        target: SessionManager

        function onAboutToSleep(): void {
            root.stop();
        }
    }

    Timer {
        id: forgotten

        interval: 120000
        onTriggered: {
            root.stop();
            root.error = Tr.tr("The camera went off by itself after two minutes.");
        }
    }

    PlugWatch {
        kinds: ["video4linux"]
        running: root.holders > 0
        onChanged: root.refresh()
    }

    HelperProcess {
        id: finder

        script: "camera.py"
    }

    HelperProcess {
        id: coverer

        script: "camera.py"
    }
}
