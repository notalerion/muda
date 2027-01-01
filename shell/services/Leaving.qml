// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at Reserve.closeAll, services/openAgain.qml and hyprshutdown (https://github.com/hyprwm/hyprshutdown), which draws a window of its own
pragma Singleton

import QtQuick
import Quickshell
import Caelestia.Models
import Caelestia.I18n
import Caelestia.Services
import qs.profiles.services
import qs.services

Singleton {
    id: root

    // "", "closing", "asking" or "going"
    property string state: ""
    // "poweroff", "reboot" or "logout"
    property string how: ""
    // The system that a restart goes to once (OtherSystems.qml), "" for the usual start
    property string into: ""
    // Where openAgain keeps the open windows, "" when it does not
    property string keepIn: ""
    // Set by the question once it is on the screen
    property bool drawn: false
    property bool attended: true
    // Nobody is there and nothing may be lost: what stays open keeps the computer from going off
    property bool unforced: false
    // Names of those who are signed in too, and whether whoever sits here said "anyway"
    property var others: []
    property bool agreed: false
    property bool refused: false
    property bool copyAgreed: false
    // What is asked before any window is closed, on the lock screen too (LeaveCard.qml): "into", "others", "copy", or ""
    property string question: ""
    readonly property bool asksFirst: root.question !== ""
    readonly property string title: root.question === "into" ? Tr.tr("Restart into %1").arg(OtherSystems.nameOf(root.into)) : root.question === "copy" ? Tr.tr("Files are still being copied") : root.question === "others" ? root.signedInText(root.others) : Tr.tr("These programs are still open")
    readonly property string about: {
        if (root.question === "into")
            return Tr.tr("This once, then the usual start again");
        if (root.question === "copy")
            return [Copies.progress >= 0 ? Tr.tr("%1 % are done.").arg(Math.floor(Copies.progress * 100)) : "", Tr.tr("What is cut off now is missing or cannot be opened.")].filter(Boolean).join(" ");
        if (root.question === "")
            return root.how === "reboot" ? Tr.tr("Save your work and close them, then the computer restarts by itself.") : root.how === "logout" ? Tr.tr("Save your work and close them, then you are signed out.") : Tr.tr("Save your work and close them, then the computer shuts down by itself.");
        return root.refused ? Tr.tr("The system did not allow it. The computer stays on.") : Tr.tr("What they have not saved is lost.");
    }
    readonly property string anyway: root.how === "reboot" ? Tr.tr("Restart anyway") : root.how === "logout" ? Tr.tr("Sign out anyway") : Tr.tr("Shut down anyway")
    // The first is the one that Enter takes
    readonly property var answers: {
        const cancel = { text: Tr.tr("Cancel"), run: () => root.cancel() };
        if (root.question === "into")
            return [cancel, { text: Tr.tr("Restart"), run: () => root.leave("reboot", true, root.into) }];
        if (root.question !== "copy")
            return [cancel, { text: root.anyway, run: () => root.question === "others" ? root.agree() : root.go() }];
        const leave = { text: root.anyway, run: () => root.leaveCopy() };
        return root.how === "poweroff" ? [{ text: Tr.tr("Shut down when it is done"), run: () => root.waitForCopy() }, leave, cancel] : [cancel, leave];
    }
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

    // why: "open" with the kinds of the windows, "signedIn" with the names of the others, "unseen" when nobody could say what is open, "refused" by logind
    signal stayed(why: string, kinds: var)

    function leaveUnforced(how: string): void {
        if (root.state !== "")
            return;
        const others = root.othersThan(how);
        if (others.length > 0) {
            root.stayed("signedIn", others);
            return;
        }
        root.unforced = true;
        root.how = how;
        root.into = "";
        root.attended = false;
        root.askWindows();
    }

    function stay(why: string): void {
        const kinds = root.programs.map(p => p.kind);
        root.cancel();
        root.stayed(why, kinds);
    }

    function goIfNoneIsOpen(): void {
        helper.call(["windows"], said => {
            if (root.unforced && clock.phase === "closeWindows" && said.pids?.every(pid => pid === Quickshell.processId))
                root.go();
        });
    }

    function othersThan(how: string): var {
        return how === "logout" ? [] : SessionManager.othersSignedIn();
    }

    function signedInText(names: var): string {
        return (names.length > 1 ? Tr.tr("%1 are still signed in") : Tr.tr("%1 is still signed in")).arg(names.join(", "));
    }

    function askForOthers(): void {
        root.agreed = false;
        root.askFirst("others");
    }

    function askInto(system: string): void {
        if (root.state !== "")
            return;
        root.how = "reboot";
        root.into = system;
        root.askFirst("into");
    }

    function leaveCopy(): void {
        root.copyAgreed = true;
        root.goOn();
    }

    function waitForCopy(): void {
        root.cancel();
        Later.afterCopy();
    }

    function goOn(): void {
        root.stopAsking();
        root.end();
    }

    function stopAsking(): void {
        clock.wait("");
        root.question = "";
        root.state = "";
    }

    function askFirst(question: string): void {
        root.drawn = false;
        root.question = question;
        root.state = "asking";
        clock.wait("showQuestion");
    }

    function agree(): void {
        root.agreed = true;
        root.refused = false;
        root.goOn();
    }

    // attended: somebody is there to answer, not so when the lid was closed
    function leave(how: string, attended = true, into = ""): void {
        if (root.question === "into")
            root.stopAsking();
        root.how = how;
        root.into = into;
        root.attended = attended;
        root.unforced = false;
        const others = root.agreed || !attended || Reserve.on ? [] : root.othersThan(how);
        if (root.question === "others") {
            if (others.length > 0)
                return;
            root.others = [];
            root.stopAsking();
        }
        if (others.length > 0) {
            root.others = others;
            root.refused = false;
            root.askForOthers();
            return;
        }
        root.end();
    }

    function end(): void {
        if (Copies.running && !root.copyAgreed && !Reserve.on) {
            if (!root.attended) {
                SessionManager.lockRequested();
                root.waitForCopy();
            } else if (root.question !== "copy") {
                root.askFirst("copy");
            }
            return;
        }
        if (SessionManager.locked || Reserve.on || root.windows().length === 0 || root.state === "asking" && !root.attended) {
            root.go();
            return;
        }
        if (root.state === "closing" || root.state === "asking")
            return;
        root.askWindows();
    }

    function askWindows(): void {
        root.commands = ({});
        root.drawn = false;
        root.state = "closing";
        clock.wait("findWindows");
        helper.call(["leave", root.keepIn], said => {
            if (clock.phase !== "findWindows")
                return;
            if (root.unforced && !said.commands)
                root.stay("unseen");
            else
                root.begin(said.commands ?? root.terminals());
        });
    }

    function begin(commands: var): void {
        if (root.state !== "closing")
            return;
        root.commands = commands;
        root.closeWindows();
        clock.wait("closeWindows");
        if (root.unforced && root.windows().length === 0)
            root.goIfNoneIsOpen();
    }

    function stillOpen(): void {
        if (root.unforced) {
            root.stay(root.programs.length > 0 ? "open" : "unseen");
        } else if (!root.attended || SessionManager.locked) {
            root.go();
        } else {
            root.state = "asking";
            clock.wait("showQuestion");
        }
    }

    // All of them, when nobody can say in which one something runs
    function terminals(): var {
        const held = {};
        for (const w of root.windows()) {
            if (ProgramFiles.heuristicLookup(w.kind)?.categories.includes("TerminalEmulator"))
                held[w.address] = "";
        }
        return held;
    }

    // As the cross of each does; nothing follows
    function closeWindows(): void {
        const all = root.windows().filter(w => !(w.address in root.commands));
        const together = root.unforced ? [] : all.filter(w => root.browsesInMany(w, all));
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
        clock.wait("");
        root.question = "";
        root.state = "going";
        Recording.afterWhole(root.depart);
    }

    function depart(): void {
        if (root.state !== "going")
            return;
        clock.wait(root.agreed && root.how !== "logout" ? "" : "goOff");
        const into = root.into;
        OtherSystems.settle(into, ready => {
            if (root.state !== "going" || root.into !== into) {
                root.keepUsualStart();
                return;
            }
            if (ready || into === "") {
                root.endNow();
                return;
            }
            root.cancel();
            OtherSystems.tellGone(into);
        });
    }

    function endNow(): void {
        if (root.how === "poweroff")
            SessionManager.poweroff();
        else if (root.how === "reboot")
            SessionManager.reboot();
        else
            SessionManager.logout();
    }

    function keepUsualStart(): void {
        OtherSystems.settle("", () => {});
    }

    function cancel(): void {
        root.stopAsking();
        root.keepUsualStart();
        root.how = "";
        root.into = "";
        root.unforced = false;
        root.others = [];
        root.agreed = false;
        root.refused = false;
        root.copyAgreed = false;
        root.commands = ({});
    }

    Connections {
        target: SessionManager

        function onEndRefused(): void {
            if (root.state !== "going" || !root.agreed || root.how === "logout")
                return;
            root.refused = true;
            root.askForOthers();
        }
    }

    function checkOpen(): void {
        if (root.asksFirst || root.open.length > 0 || root.state !== "closing" && root.state !== "asking")
            return;
        if (!root.unforced)
            root.go();
        else if (clock.phase === "closeWindows")
            root.goIfNoneIsOpen();
    }

    onOpenChanged: Qt.callLater(root.checkOpen)

    Connections {
        target: Copies

        function onRunningChanged(): void {
            if (!Copies.running && root.question === "copy")
                root.goOn();
        }
    }

    HelperProcess {
        id: helper

        script: "openagain.py"
        limit: 2
    }

    Timer {
        id: clock

        property string phase: ""

        function wait(phase: string): void {
            clock.stop();
            clock.phase = phase;
            clock.interval = ({ findWindows: 2500, closeWindows: root.unforced ? 15000 : 3000, showQuestion: 8000, goOff: 20000 })[phase] ?? 0;
            if (phase !== "")
                clock.start();
        }

        onTriggered: {
            const over = clock.phase;
            clock.phase = "";
            if (over === "findWindows")
                root.unforced ? root.stay("unseen") : root.begin(root.terminals());
            else if (over === "closeWindows")
                root.stillOpen();
            else if (over === "goOff")
                root.unforced ? root.stay("refused") : root.cancel();
            else if (!root.drawn && !SessionManager.locked)
                root.asksFirst ? root.cancel() : root.go();
        }
    }
}
