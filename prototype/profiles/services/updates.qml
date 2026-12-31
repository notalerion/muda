// SPDX-License-Identifier: GPL-3.0-or-later
// Updates of the system, programs, firmware and Muda, and the ways back. All done by modules/updates/updates.py, which
// lives on when this ends; this reads what it writes and sends wishes. No polling: one timer, for the next time to look.
// Same file in shell/profiles/services and prototype/profiles/services.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io

Scope {
    id: root

    property var tr: text => text
    property bool locked: false
    // Backup power: nothing begins by itself
    property bool waits: false
    // Opens the page of the updates
    property var opener: null

    property var state: ({})
    readonly property bool ready: state.settings !== undefined
    property bool available: true
    readonly property var settings: state.settings ?? ({})
    readonly property var found: state.found ?? ({})
    readonly property var tools: state.tools ?? ({})
    readonly property var ways: state.ways ?? ({})
    readonly property var muda: state.muda ?? ({})
    readonly property var restart: state.restart ?? ({ need: "", why: [] })
    readonly property var pacnew: state.pacnew ?? []
    readonly property var undo: state.undo ?? ({ at: 0, count: 0, missing: [] })

    // The run, live from its file
    property var run: ({})
    readonly property bool running: run.state === "working"
    // What the installation of the system could not do without internet: modules/updates/system/muda-finish does it as a
    // service and writes this. While it works it is the run, of the kind "rest"
    property var rest: ({})
    readonly property bool looking: looker.busy
    // Who did not answer the look of now yet
    property var unanswered: []
    readonly property bool working: root.running || helper.busy || slow.busy
    readonly property bool busy: root.working || root.looking
    readonly property bool buildsMuda: slow.running === "muda" || root.running && run.step === "muda"
    property int buildMinutes: 0
    readonly property string buildTime: root.buildMinutes > 0 ? root.tr("%1 min so far").arg(root.buildMinutes) : ""
    property string error: ""
    // [{ kind, name, text }] of the last check of Muda; null: not looked
    property var broken: null
    property var past: []
    // { file, text } of the settings file that is shown
    property var difference: null

    readonly property var system: found.system ?? []
    readonly property var aur: found.aur ?? []
    readonly property var flatpak: found.flatpak ?? []
    readonly property var firmware: found.firmware ?? []
    readonly property var news: found.news ?? []
    // Ask for something by hand and were not read: the update waits for it
    readonly property var warnings: news.filter(n => n.hand && !n.read)
    readonly property var newMuda: muda.release && found.muda?.new ? found.muda : null
    readonly property bool looked: (found.at ?? 0) > 0
    readonly property bool mudaWaits: root.newMuda !== null && root.newMuda.signed !== "no"
    readonly property int packages: system.length + (settings.aur ? aur.length : 0) + (settings.flatpak ? flatpak.length : 0)
    readonly property int count: root.packages + (root.mudaWaits ? 1 : 0)
    // Of Muda and the system, who gave no answer at the last look
    readonly property var silent: [found.errors?.system ? root.tr("System") : "", muda.release && found.errors?.muda ? "Muda" : ""].filter(Boolean)
    readonly property real size: system.reduce((sum, p) => sum + p.size, 0)
    readonly property bool canInstall: root.count > 0 && !root.working && (root.packages === 0 || root.warnings.length === 0) && !state.low
    readonly property bool paused: (settings.pausedUntil ?? 0) * 1000 > Date.now()

    // Groups with something in them: [{ key, title, items: [{ name, from, to, size, kind }] }]
    readonly property var groups: [
        { key: "system", title: root.tr("System"), items: root.system },
        { key: "aur", title: root.tr("AUR"), items: root.aur },
        { key: "flatpak", title: root.tr("Flatpak"), items: root.flatpak }
    ].filter(g => g.items.length > 0)

    // One of: working, building, broken, failed, restart, session, warning, waiting, partly, fine, unknown, none
    readonly property string level: !root.available || root.ready && !tools.pacman ? "none" : root.running ? "working" : root.buildsMuda ? "building" : (root.broken ?? []).length > 0 ? "broken"
        : run.state === "failed" && !root.seen ? "failed" : restart.need === "restart" && !root.mudaWaits ? "restart" : root.warnings.length > 0 && root.packages > 0 ? "warning"
        : root.count > 0 ? "waiting" : restart.need === "session" ? "session" : root.silent.length > 0 || root.newMuda ? "partly" : root.looked ? "fine" : "unknown"
    // The failure was read
    property bool seen: false

    readonly property string headline: ({
            none: root.tr("Updates come with your system"),
            working: ({ undo: root.tr("Going back"), back: root.tr("Going back"), point: root.tr("Making a restore point"), rest: root.tr("Installing the rest") })[run.kind] ?? root.tr("Updating"),
            building: root.tr("Updating Muda"),
            broken: root.tr("Something of the desktop does not load"),
            failed: root.tr("That did not work"),
            restart: root.tr("Restart needed"),
            session: root.tr("Sign out to finish"),
            warning: root.tr("Read this first"),
            waiting: root.mudaWaits && root.packages === 0 ? root.tr("A new version of Muda is there") : root.count === 1 ? root.tr("1 update available") : root.tr("%1 updates available").arg(root.count),
            partly: root.silent.length > 0 ? root.tr("Not everybody answered") : root.tr("A new version of Muda is there"),
            fine: root.tr("You're up to date"),
            unknown: root.tr("Check for the latest updates")
        })[root.level]

    readonly property string sentence: {
        if (root.looking && !root.running)
            return [root.mudaWaits ? root.mudaText : "", root.waitsText].filter(Boolean).join(" · ");
        switch (root.level) {
        case "working":
            return [root.stepText, root.buildsMuda ? root.buildTime : "", root.amountText, root.run.name ?? ""].filter(Boolean).join(" · ");
        case "building":
            return [root.tr("Building and checking the new version. This takes some minutes"), root.buildTime].filter(Boolean).join(" · ");
        case "broken":
            return root.broken.map(b => root.brokenText(b)).slice(0, 4).join(" ");
        case "failed":
            return [root.explain(root.run.error, root.run.detail), root.run.changed === false ? root.tr("Nothing was changed.") : ""].filter(Boolean).join(" ");
        case "restart":
        case "session":
            return root.restart.why.length > 0 ? root.tr("New since the start: %1").arg(root.restart.why.join(", ")) : "";
        case "warning":
            return root.tr("Arch asks for something by hand before this update.");
        case "waiting":
            return [root.mudaWaits ? root.mudaText : "", root.size > 0 ? root.tr("%1 to download").arg(root.sizeText(root.size)) : "", root.restartAfter || root.restart.need === "restart" ? root.tr("needs a restart") : "", root.lookedText].filter(Boolean).join(" · ");
        case "partly":
            return [root.silent.length > 0 ? root.tr("No answer from: %1").arg(root.silent.join(", ")) : "", root.newMuda ? root.mudaText : "", root.lookedText].filter(Boolean).join(" · ");
        case "none":
            return "";
        }
        return [root.lookedText, root.last > 0 ? root.tr("Last update: %1").arg(root.dayText(root.last)) : ""].filter(Boolean).join(" · ");
    }
    readonly property string waitsText: {
        const names = { muda: "Muda", system: root.tr("the package servers"), aur: root.tr("AUR"), flatpak: root.tr("Flatpak"), firmware: root.tr("Firmware"), news: root.tr("News of Arch") };
        return root.unanswered.length > 0 ? root.tr("Waiting for: %1").arg(root.unanswered.map(w => names[w] ?? w).join(", ")) : "";
    }
    readonly property real last: state.last ?? 0
    readonly property string lookedText: root.looked ? root.tr("Last checked: %1").arg(root.timeText(found.at)) : ""
    readonly property bool restartAfter: system.some(p => p.kind === "kernel" || p.kind === "driver")

    // Of the step of now, 0 to 1; -1 while nobody can tell
    readonly property real stepProgress: run.total > 0 ? Math.min(1, run.done / run.total) : -1
    readonly property bool inBytes: run.phase === "download" && run.total > 100000
    readonly property string amountText: !(run.total > 0) ? "" : root.inBytes ? [root.tr("%1 of %2").arg(root.sizeText(run.done) || "0 MB").arg(root.sizeText(run.total)), root.leftText].filter(Boolean).join(" · ")
        : root.tr("%1 of %2").arg(Math.min(run.done, run.total)).arg(run.total)
    // The parts of the run in their order. weight: about how much of the time it takes
    readonly property var stages: {
        const install = [["point", 4], ["lists", 3], ["download", 40], ["install", 30], ["finish", 6]];
        const system = { install, muda: [["parts", 1]], rest: install, undo: [["install", 30], ["finish", 6]], point: [["point", 1]], back: [["back", 1]] }[run.kind] ?? [];
        const weights = { muda: 60, aur: 12, flatpak: 6, fit: 20, check: 3 };
        const list = [];
        if (run.mended)
            system.unshift(["mend", 8]);
        for (const step of run.steps ?? []) {
            const now = step.name === run.step && root.running;
            const parts = step.name === "system" ? system.filter(p => p[0] !== "point" || run.kind === "point" || root.settings.point !== false && root.hasPoints) : [[step.name, weights[step.name] ?? 3]];
            const phase = run.phase === "keys" ? "lists" : run.phase;
            const at = step.name === "system" ? parts.findIndex(p => p[0] === phase) : 0;
            parts.forEach((p, i) => list.push({
                    key: p[0],
                    weight: p[1],
                    state: step.state === "done" ? "done" : step.state === "failed" ? (i < at ? "done" : i === Math.max(0, at) ? "failed" : "waiting") : !now || i > at ? "waiting" : i < at ? "done" : "now"
                }));
        }
        return list;
    }
    // Of all of it, 0 to 1. A step that turns up in the middle or begins anew never takes it back
    property real progress: 0
    property var progressOf: null
    readonly property real counted: {
        if (!root.running)
            return 0;
        const all = root.stages.reduce((sum, s) => sum + s.weight, 0);
        return all > 0 ? root.stages.reduce((sum, s) => sum + (s.state === "done" ? s.weight : s.state === "now" ? s.weight * Math.max(0, root.stepProgress) : 0), 0) / all : 0;
    }
    onCountedChanged: Qt.callLater(root.keepProgress)
    // Later, when run and stages belong together: a new run beside the done stages of the last one counted as all of it
    function keepProgress(): void {
        root.progress = root.running && root.progressOf === root.run.id ? Math.max(root.progress, root.counted) : root.counted;
        root.progressOf = root.run.id;
    }
    // [when, bytes] at the start of the download, for the time that is left
    property var loadedFrom: null
    readonly property string leftText: {
        const from = root.loadedFrom;
        const gone = from ? (Date.now() - from[0]) / 1000 : 0;
        const got = from ? run.done - from[1] : 0;
        if (!root.inBytes || gone < 8 || got <= 0)
            return "";
        const left = (run.total - run.done) * gone / got;
        return left < 60 ? root.tr("less than a minute left") : root.tr("about %1 min left").arg(Math.ceil(left / 60));
    }

    // The window that shows the run
    property bool showing: false

    function stageText(key: string): string {
        return ({
                muda: root.tr("Muda"),
                parts: root.tr("Muda's part for the system"),
                mend: root.tr("Repairing the last update"),
                point: root.tr("Restore point"),
                lists: root.tr("Reading the lists"),
                download: root.tr("Download"),
                install: run.kind === "undo" ? root.tr("Putting back") : root.tr("Installation"),
                finish: root.tr("Finishing"),
                back: root.tr("Bringing the old state back"),
                aur: root.tr("Programs from the AUR"),
                flatpak: root.tr("Flatpak programs"),
                fit: root.tr("Fitting Muda to the new system"),
                check: root.tr("Checking that everything loads")
            })[key] ?? key;
    }

    readonly property string stepText: ({
            password: root.tr("Waiting for your password"),
            parts: root.tr("Renewing Muda's part for the system"),
            mend: root.tr("Repairing the last update, it was cut off"),
            point: root.tr("Making a restore point"),
            lists: root.tr("Reading the lists"),
            keys: root.tr("Renewing the keys"),
            download: root.tr("Downloading"),
            install: root.run.kind === "undo" ? root.tr("Putting back") : root.tr("Installing"),
            finish: root.tr("Finishing"),
            back: root.tr("Bringing the old state back"),
            build: root.tr("Building")
        })[run.phase] ?? ({
            muda: root.tr("Updating Muda first. This takes some minutes"),
            aur: root.tr("Programs from the AUR"),
            flatpak: root.tr("Flatpak programs"),
            fit: root.tr("Fitting Muda to the new system"),
            check: root.tr("Checking that everything loads")
        })[run.step] ?? root.tr("Starting")

    // What did not work in a run that went on: [text]
    readonly property var leftovers: run.kind === "rest" ? (run.missing ?? []).length > 0 ? [root.tr("Not available any more: %1.").arg(run.missing.join(", "))] : [] : run.state !== "done" ? [] : [...(run.old ? [root.tr("Muda's part for the system stayed as it was: %1").arg(run.old)] : []), ...(run.steps ?? []).filter(s => s.state === "failed").map(s => `${({ muda: "Muda", system: "Muda", aur: root.tr("AUR"), flatpak: root.tr("Flatpak"), fit: "Muda", check: "Muda" })[s.name] ?? s.name}: ${root.explain(s.error, s.detail)}`)]

    // --- Restore points ---
    readonly property var points: ways.known ?? []
    readonly property bool hasPoints: (ways.kind ?? "none") !== "none"
    readonly property string waysText: root.hasPoints ? root.tr("Before each update the system is saved with %1. Your own files are not part of it").arg(ways.kind) : ways.file && ways.file !== "btrfs" ? root.tr("This disk uses %1, which cannot save states of the system. The packages of before are kept, to go back with them").arg(ways.file) : root.tr("No program for restore points is set up (snapper or timeshift). The packages of before are kept, to go back with them")
    readonly property string menuText: ({
            on: root.tr("Restore points are in the menu when the computer starts (GRUB)"),
            limine: root.tr("Restore points are in the menu when the computer starts (Limine)"),
            off: root.tr("Restore points can be in the menu when the computer starts")
        })[ways.menu] ?? root.tr("This boot loader does not show restore points; go back from here")
    readonly property string undoText: undo.count === 0 ? root.tr("There is no update to undo") : undo.missing.length > 0 ? root.tr("Not possible: %1 packages of before are gone").arg(undo.missing.length) : root.tr("%1 packages back to the version before %2").arg(undo.count).arg(root.dayText(undo.at))

    // --- Choices ---
    readonly property var everyChoices: [
        { text: root.tr("Only when I ask"), value: 0 },
        { text: root.tr("Every day"), value: 1 },
        { text: root.tr("Every week"), value: 7 }
    ]
    readonly property var hourChoices: Array.from({ length: 24 }, (_, h) => ({ text: new Date(2000, 0, 1, h).toLocaleTimeString(Qt.locale(), Locale.ShortFormat), value: h }))
    readonly property string mudaText: {
        if (!muda.release)
            return root.tr("Runs from its source here, so it does not update itself");
        if (helper.running === "muda" || slow.running === "muda")
            return root.tr("Building and checking the new version. This takes some minutes");
        if (root.newMuda)
            return [root.tr("Version %1 is there").arg(root.newMuda.to), root.newMuda.signed === "yes" ? root.tr("signed") : root.newMuda.signed === "no" ? root.tr("the signature is wrong, it is not installed") : root.tr("not signed, checked by its checksums")].join(" · ");
        return root.tr("Version %1").arg(muda.version || muda.release);
    }

    function dayText(seconds: real): string {
        return new Date(seconds * 1000).toLocaleDateString(Qt.locale(), Locale.ShortFormat);
    }

    function timeText(seconds: real): string {
        const day = new Date(seconds * 1000);
        const time = day.toLocaleTimeString(Qt.locale(), Locale.ShortFormat);
        return day.toDateString() === new Date().toDateString() ? root.tr("Today, %1").arg(time) : `${root.dayText(seconds)}, ${time}`;
    }

    function sizeText(bytes: real): string {
        return bytes >= 1e9 ? `${(bytes / 1e9).toFixed(1)} GB` : bytes >= 1e6 ? `${Math.round(bytes / 1e6)} MB` : bytes > 0 ? `${Math.max(1, Math.round(bytes / 1e3))} kB` : "";
    }

    function versions(p: var): string {
        return p.from ? `${p.from} → ${p.to}` : p.to;
    }

    function brokenText(b: var): string {
        return ({
                libs: root.tr("Libraries are gone: %1.").arg(b.name),
                safe: root.tr("The desktop started with less, because it failed before."),
                module: root.tr("The module %1 does not start.").arg(b.name),
                part: root.tr("%1 does not load.").arg(b.name),
                shell: root.tr("The program of the desktop does not start.")
            })[b.kind] ?? b.name;
    }

    // A word of updates.py, or the text of a program
    function explain(word: string, detail: string): string {
        return ({
                cancelled: root.tr("The password was not given."),
                refused: root.tr("The password was not given."),
                locked: root.tr("Another program is installing now. Try again when it is done."),
                battery: root.tr("The battery is too low. Plug in the charger first."),
                news: root.tr("Read the news of Arch first."),
                busy: root.tr("It is already working."),
                offline: root.tr("The servers could not be reached."),
                space: root.tr("There is not enough space on the disk."),
                conflict: root.tr("Two packages exclude each other, and one has to be chosen by hand: %1").arg(detail),
                files: root.tr("Files that belong to no package are in the way: %1").arg(detail),
                keys: root.tr("A signature is not right."),
                depends: root.tr("Something installed needs an older version: %1").arg(detail),
                point: root.tr("The restore point could not be made, so the update did not start. %1").arg(detail),
                contrib: root.tr("Needs the packages pacman-contrib and fakeroot."),
                drivers: root.tr("The driver could not be installed. %1").arg(detail),
                polkit: root.tr("Needs the package polkit."),
                interrupted: root.tr("It was cut off."),
                nopoint: root.tr("This restore point is gone."),
                home: root.tr("Here your own files are part of the system's restore points and would go back too. Undo the last update instead."),
                boot: root.tr("The kernel lies outside the restore points and would not fit. Undo the last update instead."),
                layout: root.tr("The disk is arranged in a way that is not known here. Use the menu when the computer starts."),
                missing: root.tr("These packages of before are gone: %1").arg(detail),
                nothing: root.tr("There is no update to undo."),
                byhand: root.tr("This file can lock you out. Change it by hand."),
                parts: root.tr("Muda's part for the system could not be renewed; the one of now stays. %1").arg(detail),
                rebuild: root.tr("Muda could not be fitted to the new system; the old build stays. %1").arg(detail),
                muda: root.tr("Muda could not be updated; the version of now stays. %1").arg(detail)
            })[word] ?? (detail || word || "");
    }

    // --- Wishes ---
    function ask(args: var, then: var): void {
        root.error = "";
        helper.call(args, said => {
            root.error = said.ok ? "" : root.explain(said.error, said.detail ?? "");
            root.load();
            then?.(said);
        }, null);
    }

    function load(): void {
        helper.call(["status"], said => {
            root.available = said.ok || said.error !== "No answer";
            if (!said.ok)
                return;
            root.state = said;
            if (Object.keys(said.run).length > 0 && root.rest.state !== "working")
                root.run = said.run;
            // The program that told how far it is ended with the old desktop
            if (said.stale)
                Quickshell.execDetached(["python3", root.program, "follow"]);
            root.plan();
        }, null);
    }

    function refresh(): void {
        if (!root.running)
            root.load();
    }

    function look(): void {
        root.seen = true;
        root.error = "";
        root.lookNow(() => root.load());
    }

    function lookNow(then: var): void {
        if (root.looking)
            return;
        root.unanswered = [];
        looker.call(["look"], said => {
            root.unanswered = [];
            root.error = said.ok ? "" : root.explain(said.error, said.detail ?? "");
            then();
        }, said => {
            const muda = root.unanswered.includes("muda") && !said.waits?.includes("muda");
            root.unanswered = said.waits ?? [];
            if (muda && root.unanswered.length > 0)
                root.load();
        });
    }

    // What was answered so far stays
    function stopLooking(): void {
        if (!root.looking)
            return;
        root.triedAt = Date.now();
        looker.stop();
        root.unanswered = [];
        root.load();
    }

    function start(args: var): void {
        // The run tells of itself a moment later: a second click would wait and then do it all again
        if (root.running || starter.running)
            return;
        root.error = "";
        root.seen = false;
        root.broken = null;
        root.showing = true;
        starter.command = ["setsid", "--fork", "--wait", "python3", root.program, "run", ...args];
        starter.running = true;
    }

    function install(): void {
        if (!root.canInstall)
            return;
        root.stopLooking();
        root.start(root.packages > 0 ? [] : ["muda"]);
    }

    function undoLast(): void {
        root.start(["undo"]);
    }

    function makePoint(): void {
        root.start(["point"]);
    }

    function goBack(id: string): void {
        root.start(["back", id]);
    }

    function findPoints(): void {
        root.ask(["points"], null);
    }

    function prepare(): void {
        root.ask(["prepare"], null);
    }

    function showInMenu(): void {
        root.ask(["bootmenu"], null);
    }

    function set(key: string, value: var): void {
        root.ask(["set", key, JSON.stringify(value)], null);
    }

    function pause(days: int): void {
        root.set("pausedUntil", days > 0 ? Math.round(Date.now() / 1000) + days * 86400 : 0);
    }

    function readNews(id: string): void {
        root.ask(["read", id], null);
    }

    function openNews(item: var): void {
        if (/^https:\/\/([a-z]+\.)?archlinux\.org\//.test(item.link))
            Qt.openUrlExternally(item.link);
    }

    function installFirmware(id: string): void {
        root.askSlow(["firmware", id]);
    }

    function updateMuda(): void {
        root.stopLooking();
        root.start(["muda"]);
    }

    function mudaBack(): void {
        root.askSlow(["muda-back"]);
    }

    function askSlow(args: var, then: var): void {
        root.error = "";
        slow.call(args, said => {
            root.error = said.ok ? "" : root.explain(said.error, said.detail ?? "");
            if (said.ok)
                then?.();
            root.load();
        }, null);
    }

    function showDifference(file: string): void {
        root.ask(["pacnew", "show", file], said => root.difference = said.ok ? { file, text: said.text } : null);
    }

    // take: true for the new file, false for the one of now
    function settle(file: string, take: bool): void {
        root.difference = null;
        root.ask(["pacnew", take ? "take" : "keep", file], null);
    }

    function check(): void {
        helper.call(["check"], said => root.broken = said.broken ?? null, null);
    }

    function readPast(): void {
        helper.call(["history"], said => root.past = said.items ?? [], null);
    }

    function dismiss(): void {
        root.seen = true;
        root.broken = null;
    }

    function restartNow(): void {
        Quickshell.execDetached(["systemctl", "reboot"]);
    }

    function tryRest(): void {
        root.showing = false;
        Quickshell.execDetached(["pkexec", "systemctl", "start", "--no-block", "muda-finish.service"]);
    }

    function followRest(now: var): void {
        const before = root.rest.state ?? "";
        root.rest = now;
        waiting.running = now.state === "waiting" && now.error !== "locked" && !waiting.told;
        if (now.state === "working")
            root.run = { kind: "rest", state: "working", step: "system", phase: now.step, steps: [{ name: "system", state: "now" }], name: now.name, done: now.done, total: now.total, point: now.point };
        else if (before === "working")
            root.run = { kind: "rest", state: now.state === "failed" ? "failed" : "done", steps: [{ name: "system", state: now.state === "failed" ? "failed" : "done" }], error: now.error, detail: now.detail, missing: now.missing, restart: now.restart };
        if (before === now.state)
            return;
        if (now.state === "waiting" && root.showing && before === "working")
            root.showing = false;
        if (now.state === "working")
            notice.tell(root.tr("Installing the rest"), root.tr("Programs and drivers that had to wait for the internet. You can go on working."), root.tr("Show"), "rest");
        else if (now.state === "failed")
            notice.tell(root.tr("The rest could not be installed"), root.explain(now.error, now.detail), root.tr("Try again"), "again");
        else if (now.state === "done" && (before || now.restart))
            notice.tell(root.tr("Everything is installed"), [...root.leftovers, now.restart ? root.tr("Restart to use all of it.") : ""].filter(Boolean).join(" "), now.restart ? root.tr("Restart now") : root.tr("Show"), now.restart ? "restart" : "rest");
    }

    // --- By itself ---

    // In the waiting hours nobody looks, tells or builds
    function quietUntil(now: date): real {
        const s = root.settings;
        let until = Math.max(0, (s.pausedUntil ?? 0) * 1000);
        if (!s.quiet || s.quietFrom === s.quietTo)
            return until;
        const hour = now.getHours();
        const inside = s.quietFrom < s.quietTo ? hour >= s.quietFrom && hour < s.quietTo : hour >= s.quietFrom || hour < s.quietTo;
        if (inside) {
            const end = new Date(now);
            end.setHours(s.quietTo, 0, 0, 0);
            if (end <= now)
                end.setDate(end.getDate() + 1);
            until = Math.max(until, end.getTime());
        }
        return until;
    }

    // Days between two looks. Muda that keeps itself new needs one a day, also when nobody wants to hear of the rest
    readonly property real every: root.settings.every > 0 ? root.settings.every : root.settings.autoMuda && root.muda.release ? 1 : 0

    function plan(): void {
        next.stop();
        if (!(root.every > 0))
            return;
        const due = Math.max(((root.found.at ?? 0) + root.every * 86400) * 1000, root.triedAt + 3600000, root.quietUntil(new Date()));
        // Five minutes after the start at the soonest; a timer cannot wait longer than 24 days
        next.interval = Math.min(Math.max(due - Date.now(), 300000), 86400000);
        next.start();
    }

    property real triedAt: 0

    onWaitsChanged: {
        if (!root.waits && root.ready)
            root.plan();
    }

    function byItself(): void {
        if (root.waits)
            return;
        const now = new Date();
        const due = ((root.found.at ?? 0) + root.every * 86400) * 1000;
        if (root.busy || due > now.getTime() || root.quietUntil(now) > now.getTime()) {
            root.plan();
            return;
        }
        root.triedAt = now.getTime();
        const count = () => root.packages + (root.mudaWaits && !root.settings.autoMuda ? 1 : 0);
        const before = count();
        root.lookNow(() => {
            helper.call(["status"], said => {
                if (!said.ok)
                    return;
                root.state = said;
                root.plan();
                if (root.settings.every > 0 && count() > 0 && count() !== before || root.warnings.length > 0)
                    notice.tell(root.headline, root.sentence, root.tr("Show"), "show");
                if (root.settings.autoMuda && root.newMuda && root.newMuda.signed !== "no" && !said.low)
                    root.askSlow(["muda"], () => notice.tellNewMuda());
            }, null);
        });
    }

    Timer {
        property real since: 0

        function count(): void {
            root.buildMinutes = Math.floor((Date.now() - since) / 60000);
        }

        interval: 20000
        repeat: true
        running: root.buildsMuda
        onRunningChanged: {
            since = root.running && root.run.at > 0 ? root.run.at * 1000 : Date.now();
            count();
        }
        onTriggered: count()
    }

    Timer {
        id: next

        onTriggered: root.byItself()
    }

    // After an update the first start looks once whether everything loads
    Timer {
        interval: 30000
        running: Boolean(root.state.after) && !root.running
        onTriggered: helper.call(["checked"], said => {
            root.broken = said.broken ?? [];
            if (root.broken.length > 0)
                notice.tell(root.tr("Something of the desktop does not load"), root.broken.map(b => root.brokenText(b)).slice(0, 3).join(" "), root.tr("Go back"), "show");
        }, null)
    }

    // Written by root in /run; not there on most computers
    FileView {
        id: restFile

        path: "/run/muda/finish.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            try {
                root.followRest(JSON.parse(text()));
            } catch (e) {}
        }
    }

    // Wi-Fi needs a moment after the sign-in: only who stays without internet is told
    Timer {
        id: waiting

        property bool told: false

        interval: 60000
        onTriggered: {
            waiting.told = true;
            notice.tell(root.tr("Something is still missing"), [root.rest.drivers ? root.tr("The driver of the graphics card comes with the first internet connection.") : "", (root.rest.choices ?? []).length > 0 || !root.rest.drivers ? root.tr("Your programs come with the first internet connection.") : ""].filter(Boolean).join(" "), "", "");
        }
    }

    property string stateBefore: ""

    onRunChanged: {
        // It has its own messages, see followRest
        if (root.run.kind === "rest") {
            root.stateBefore = root.run.state;
            root.loadedFrom = root.run.phase !== "download" ? null : root.loadedFrom ?? [Date.now(), root.run.done];
            return;
        }
        // Only from `run`: what hangs on it may still have its old value here
        const working = root.run.state === "working";
        if (root.run.phase !== "download")
            root.loadedFrom = null;
        else if (!root.loadedFrom)
            root.loadedFrom = [Date.now(), root.run.done];
        // The desktop started again in the middle of it
        if (working && root.stateBefore === "")
            root.showing = true;
        const ended = root.stateBefore === "working" && root.run.state && !working;
        const newMuda = root.run.state === "done" && (root.run.steps ?? []).some(s => s.name === "muda" && s.state === "done");
        if (ended && newMuda)
            notice.tellNewMuda();
        else if (ended && !root.showing)
            notice.tell(root.run.state === "done" ? root.tr("The update is done") : root.tr("That did not work"), "", root.tr("Show"), "show");
        if (root.run.state)
            root.stateBefore = root.run.state;
        if (root.run.state === "done" && root.run.broken?.length > 0 && !root.seen)
            root.broken = root.run.broken;
    }

    readonly property string folder: `${String(Quickshell.env("MUDA_MODULES_ROOT") || "") || Quickshell.shellPath("../modules")}/updates`
    readonly property string program: `${root.folder}/updates.py`
    readonly property string stateFolder: `${Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state"}/muda/updates`

    HelperProcess {
        id: helper

        script: `file://${root.program}`
    }

    HelperProcess {
        id: looker

        script: `file://${root.program}`
    }

    // Minutes: the rest does not wait for it
    HelperProcess {
        id: slow

        script: `file://${root.program}`
    }

    // In a session of its own (setsid), so that it goes on without the desktop
    Process {
        id: starter

        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const said = JSON.parse(text.trim().split("\n").pop());
                    root.error = said.ok ? "" : root.explain(said.error, said.detail ?? "");
                } catch (e) {}
            }
        }
        onExited: { // qmllint disable signal-handler-parameters
            progressFile.reload();
            root.load();
        }
    }

    FileView {
        id: progressFile

        path: root.ready ? `${root.stateFolder}/run.json` : ""
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            try {
                root.run = JSON.parse(text());
            } catch (e) {}
        }
    }

    Process {
        id: notice

        function tell(title: string, text: string, action: string, name: string): void {
            // It runs as long as its message lies in the centre: the new one takes its place
            running = false;
            command = ["notify-send", "-a", root.tr("Updates"), "-i", "system-software-update", ...(action ? ["-A", `${name}=${action}`] : []), "--", title, text.replace(/&/g, "&amp;").replace(/</g, "&lt;")];
            running = true;
        }

        function tellNewMuda(): void {
            tell(root.tr("Muda was updated"), root.tr("The new version is used after the next sign in. You can go back to the one before."), root.tr("Show"), "show");
        }

        stdout: StdioCollector {
            onStreamFinished: {
                if (root.locked)
                    return;
                const chosen = text.trim();
                if (chosen === "show")
                    root.opener?.();
                else if (chosen === "rest")
                    root.showing = true;
                else if (chosen === "restart")
                    root.restartNow();
                else if (chosen === "again")
                    root.tryRest();
            }
        }
    }

    Component.onCompleted: root.load()
}
