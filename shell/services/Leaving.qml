// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at Reserve.closeAll, services/openAgain.qml and hyprshutdown (https://github.com/hyprwm/hyprshutdown), which draws a window of its own
pragma Singleton

import QtQuick
import Quickshell
import Caelestia.Services
import qs.profiles.services
import qs.services

Singleton {
    id: root

    // "", "closing", "asking" or "going"
    property string state: ""
    // "poweroff", "reboot" or "logout"
    property string how: ""
    // Where openAgain keeps the open windows, "" when it does not
    property string keepIn: ""
    // Set by the question once it is on the screen
    property bool drawn: false
    property bool attended: true
    // { address: command } of the terminals in which something runs
    property var commands: ({})

    readonly property var browsers: /(^|[.-])(firefox|librewolf|zen|chrom\w*|brave|vivaldi|opera|edge)([.-]|$)/i
    readonly property var open: root.state === "" ? [] : root.windows()
    // One for each program: { address, kind, title, command, count }
    readonly property var programs: {
        const found = new Map();
        for (const w of root.open) {
            const key = `${w.pid} ${w.kind}`;
            const known = found.get(key);
            found.set(key, known ? Object.assign({}, known, { count: known.count + 1 }) : {
                address: w.address,
                kind: w.kind,
                title: w.title,
                command: root.commands[w.address] ?? "",
                count: 1
            });
        }
        return [...found.values()];
    }

    // The windows of this shell end with it
    function windows(): var {
        return Object.entries(Hypr.windowFacts).filter(([, fact]) => fact.ipc && fact.ipc.mapped !== false && fact.ipc.pid !== Quickshell.processId).map(([address, fact]) => ({
                    address,
                    kind: String(fact.ipc.class || fact.ipc.initialClass || ""),
                    title: String(fact.ipc.title ?? ""),
                    pid: Number(fact.ipc.pid ?? 0),
                    x11: Boolean(fact.ipc.xwayland)
                }));
    }

    // attended: somebody is there to answer, not so when the lid was closed
    function leave(how: string, attended = true): void {
        root.how = how;
        root.attended = attended;
        if (SessionManager.locked || Reserve.on || root.windows().length === 0 || root.state === "asking" && !attended) {
            root.go();
            return;
        }
        if (root.state === "closing" || root.state === "asking")
            return;
        root.commands = ({});
        root.drawn = false;
        root.state = "closing";
        unanswered.restart();
        helper.call(["leave", root.keepIn], said => {
            if (unanswered.running)
                root.begin(said.commands ?? root.terminals());
        });
    }

    function begin(commands: var): void {
        unanswered.stop();
        if (root.state !== "closing")
            return;
        root.commands = commands;
        root.closeWindows();
        patience.restart();
    }

    // All of them, when nobody can say in which one something runs
    function terminals(): var {
        const held = {};
        for (const w of root.windows()) {
            if (DesktopEntries.heuristicLookup(w.kind)?.categories.includes("TerminalEmulator"))
                held[w.address] = "";
        }
        return held;
    }

    // As the cross of each does; nothing follows
    function closeWindows(): void {
        const all = root.windows().filter(w => !(w.address in root.commands));
        const together = all.filter(w => root.browsesInMany(w, all));
        for (const pid of new Set(together.map(w => w.pid)))
            Quickshell.execDetached(["kill", "-TERM", String(pid)]);
        for (const w of all.filter(w => !together.includes(w))) {
            const selector = Hypr.windowAddress(w.address);
            if (selector)
                Hypr.dispatch(`hl.dsp.window.close({ window = ${Hypr.luaString(selector)} })`);
        }
    }

    // Closed one by one, a browser brings back only the last window; ended as a whole, all of them.
    // The number an X11 program gives itself may be one inside its container
    function browsesInMany(w: var, all: var): bool {
        return !w.x11 && w.pid > 1 && root.browsers.test(w.kind) && all.filter(o => o.pid === w.pid).length > 1;
    }

    function go(): void {
        unanswered.stop();
        patience.stop();
        unseen.stop();
        root.state = "going";
        heldBack.restart();
        if (root.how === "poweroff")
            SessionManager.poweroff();
        else if (root.how === "reboot")
            SessionManager.reboot();
        else
            SessionManager.logout();
    }

    function cancel(): void {
        unanswered.stop();
        patience.stop();
        unseen.stop();
        heldBack.stop();
        root.state = "";
        root.how = "";
        root.commands = ({});
    }

    onOpenChanged: {
        if (root.open.length === 0 && (root.state === "closing" || root.state === "asking"))
            root.go();
    }

    HelperProcess {
        id: helper

        script: "openagain.py"
        limit: 2
    }

    Timer {
        id: unanswered

        interval: 2500
        onTriggered: root.begin(root.terminals())
    }

    Timer {
        id: patience

        interval: 3000
        onTriggered: {
            if (!root.attended || SessionManager.locked) {
                root.go();
                return;
            }
            root.state = "asking";
            unseen.restart();
        }
    }

    Timer {
        id: unseen

        interval: 8000
        onTriggered: {
            if (!root.drawn && !SessionManager.locked)
                root.go();
        }
    }

    Timer {
        id: heldBack

        interval: 20000
        onTriggered: root.cancel()
    }
}
