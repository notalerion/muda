// SPDX-License-Identifier: GPL-3.0-or-later
// Updates of the system, programs, firmware and Muda, and the ways back. All done by modules/updates/updates.py, which
// lives on when this ends; this reads what it writes and sends wishes. No polling: one timer, for the next time to look.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia.I18n
import Caelestia.Services
import qs.modules.nexus
import qs.pieces
import qs.services
import qs.utils
import "updates.js" as Sums

Scope {
    id: root

    readonly property bool locked: SessionManager.locked
    // Backup power: nothing begins by itself
    readonly property bool waits: Reserve.on || Internet.quiet
    property var clock: null
    // Programs that were open meanwhile: oldPrograms.qml
    property var stillOld: null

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
    readonly property bool buildsMuda: root.running && run.step === "muda"
    readonly property int buildMinutes: Math.floor((minutes.date.getTime() / 1000 - root.run.at) / 60)
    readonly property string buildTime: root.buildsMuda && root.buildMinutes > 0 ? Tr.tr("%1 min so far").arg(root.buildMinutes) : ""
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
    readonly property bool onlyApps: Boolean(root.settings.flatpak) && root.flatpak.length > 0 && root.system.length === 0 && !found.errors?.system && !(settings.aur && root.aur.length > 0) && !root.mudaWaits
    readonly property bool newsHolds: root.warnings.length > 0 && root.packages > 0 && !root.onlyApps
    // { need, free } in bytes: the updates do not fit on the disk
    readonly property var short: root.packages > 0 ? root.state.short ?? null : null
    readonly property bool wantsRoom: root.level === "failed" ? ["space", "half"].includes(root.run.error) : root.level === "warning" && !root.newsHolds
    readonly property int count: root.packages + (root.mudaWaits ? 1 : 0)
    // Of Muda and the system, who gave no answer at the last look
    readonly property var silent: [found.errors?.system ? Tr.tr("System") : "", muda.release && found.errors?.muda ? "Muda" : ""].filter(Boolean)
    readonly property real size: system.reduce((sum, p) => sum + p.size, 0)
    readonly property bool canInstall: root.count > 0 && !root.working && !root.newsHolds && !root.short && !state.low
    readonly property bool paused: (settings.pausedUntil ?? 0) * 1000 > Date.now()

    // Groups with something in them: [{ key, title, items: [{ name, from, to, size, kind }] }]
    readonly property var groups: [
        { key: "muda", title: "Muda", items: root.mudaWaits ? [{ name: "Muda", from: root.newMuda.from, to: root.newMuda.to, size: 0, kind: "desktop" }] : [] },
        { key: "system", title: Tr.tr("System"), items: root.system },
        { key: "aur", title: Tr.tr("AUR"), items: root.aur },
        { key: "flatpak", title: Tr.tr("Flatpak"), items: root.flatpak }
    ].filter(g => g.items.length > 0)

    // One of: working, broken, failed, restart, session, warning, waiting, partly, fine, unknown, none
    readonly property string level: !root.available || root.ready && !tools.pacman ? "none" : root.running ? "working" : (root.broken ?? []).length > 0 ? "broken"
        : run.state === "failed" && !root.seen ? "failed" : restart.need === "restart" && !root.mudaWaits ? "restart" : root.newsHolds || root.short ? "warning"
        : root.count > 0 ? "waiting" : restart.need === "session" ? "session" : root.silent.length > 0 || root.newMuda ? "partly" : root.looked ? "fine" : "unknown"
    // The failure was read
    readonly property bool seen: root.seenNow || root.run.id > 0 && readRun.values.run === root.run.id
    property bool seenNow: false

    Kept {
        id: readRun

        name: "updates-read"
        folder: Paths.state
        standards: ({ run: 0 })
    }

    function haveSeen(): void {
        root.seenNow = true;
        if (root.run.id > 0)
            readRun.change({ run: root.run.id });
    }

    readonly property string headline: ({
            none: Tr.tr("Updates come with your system"),
            working: ({ muda: Tr.tr("Updating Muda"), undo: Tr.tr("Going back"), back: Tr.tr("Going back"), point: Tr.tr("Making a restore point"), rest: Tr.tr("Installing the rest") })[run.kind] ?? Tr.tr("Updating"),
            broken: Tr.tr("Something of the desktop does not load"),
            failed: Tr.tr("That did not work"),
            restart: Tr.tr("Restart needed"),
            session: Tr.tr("Sign out to finish"),
            warning: root.newsHolds ? Tr.tr("Read this first") : Tr.tr("Not enough room on the disk"),
            waiting: root.mudaWaits && root.packages === 0 ? Tr.tr("A new version of Muda is there") : root.count === 1 ? Tr.tr("1 update available") : Tr.tr("%1 updates available").arg(root.count),
            partly: root.silent.length > 0 ? Tr.tr("Not everybody answered") : Tr.tr("A new version of Muda is there"),
            fine: Tr.tr("You're up to date"),
            unknown: Tr.tr("Check for the latest updates")
        })[root.level]

    // `error` stands in a line of its own, which has the button already
    readonly property bool needsRootCopy: AppRun.needsRootCopy(root.sentence) && !AppRun.needsRootCopy(root.error)
    readonly property string sentence: {
        if (root.looking && !root.running)
            return [root.mudaWaits ? root.mudaText : "", root.waitsText].filter(Boolean).join(" · ");
        switch (root.level) {
        case "working":
            return [root.stepText, root.buildTime, root.amountText, root.run.name ?? ""].filter(Boolean).join(" · ");
        case "broken":
            return root.broken.map(b => root.brokenText(b)).slice(0, 4).join(" ");
        case "failed":
            return [root.explain(root.run.error, root.run.detail), root.run.changed === false ? Tr.tr("Nothing was changed.") : ""].filter(Boolean).join(" ");
        case "restart":
        case "session":
            return root.restart.why.length > 0 ? Tr.tr("New since the start: %1").arg(root.restart.why.join(", ")) : "";
        case "warning":
            return root.newsHolds ? Tr.tr("Arch asks for something by hand before this update.") : root.roomText(root.short.need, root.short.free);
        case "waiting":
            return [root.costText, root.mudaWaits ? root.mudaText : "", root.mudaWaits ? root.mudaTakes : "", root.size > 0 ? Tr.tr("%1 to download").arg(root.sizeText(root.size)) : "", root.restartAfter || root.restart.need === "restart" ? Tr.tr("needs a restart") : "", root.aurText, root.lookedText].filter(Boolean).join(" · ");
        case "partly":
            return [root.silent.length > 0 ? Tr.tr("No answer from: %1").arg(root.silent.join(", ")) : "", root.newMuda ? root.mudaText : "", root.aurText, root.lookedText].filter(Boolean).join(" · ");
        case "none":
            return "";
        }
        return [root.aurText, root.lookedText, root.last > 0 ? Tr.tr("Last update: %1").arg(root.dayText(root.last)) : ""].filter(Boolean).join(" · ");
    }
    readonly property string mudaTakes: Tr.tr("Updating Muda takes some minutes, up to a quarter of an hour when this computer has to build it")
    readonly property string aurText: state.aurWaits ? Tr.tr("New versions from the AUR wait until you switch on \"Programs from the AUR\"") : ""
    readonly property string waitsText: {
        const names = { muda: "Muda", system: Tr.tr("the package servers"), aur: Tr.tr("AUR"), flatpak: Tr.tr("Flatpak"), firmware: Tr.tr("Firmware"), news: Tr.tr("News of Arch") };
        return root.unanswered.length > 0 ? Tr.tr("Waiting for: %1").arg(root.unanswered.map(w => names[w] ?? w).join(", ")) : "";
    }
    readonly property bool beta: ["beta", "dev"].includes(muda.channel ?? "")
    // The connection counts what it loads: nothing large comes by itself, a press loads anyway
    readonly property bool metered: Nmcli.metered
    readonly property bool comesAlone: root.settings.autoMuda === true && !root.beta && root.mudaWaits && !root.wentBack
    // Somebody went back from the version that waits
    readonly property bool wentBack: root.newMuda !== null && (root.muda.left ?? []).includes(root.newMuda.to)
    readonly property bool restHeld: root.rest.state === "waiting" && root.rest.error === "metered"
    readonly property string costText: !root.metered ? "" : root.comesAlone ? Tr.tr("Muda waits for another network, this one counts what it loads") : root.count > 0 ? Tr.tr("This network counts what it loads") : ""
    // In place of "Install all"; "" where it costs nothing
    readonly property string anywayText: !root.metered ? "" : root.size > 0 ? Tr.tr("Load now anyway (%1)").arg(root.sizeText(root.size)) : Tr.tr("Load now anyway")
    // Found, and held back until now
    readonly property bool pending: root.comesAlone && Nmcli.isConnected && !root.metered && !root.state.low && !root.working && root.run.state !== "failed"
    readonly property real last: state.last ?? 0
    readonly property string lookedText: root.looked ? Tr.tr("Last checked: %1").arg(root.timeText(found.at)) : ""
    readonly property bool restartAfter: system.some(p => p.kind === "kernel" || p.kind === "driver")

    // Of the step of now, 0 to 1; -1 while nobody can tell
    // A build has several parts, and says only of the one of now how far it is
    readonly property real stepProgress: run.total > 0 && run.phase !== "build" ? Math.min(1, run.done / run.total) : -1
    readonly property bool inBytes: run.phase === "download" && run.total > 100000
    readonly property string amountText: !(run.total > 0) ? "" : root.inBytes ? [Tr.tr("%1 of %2").arg(root.sizeText(run.done) || "0 MB").arg(root.sizeText(run.total)), root.leftText].filter(Boolean).join(" · ")
        : Tr.tr("%1 of %2").arg(Math.min(run.done, run.total)).arg(run.total)
    readonly property var stages: Sums.stages(root.run, root.settings.point !== false && root.hasPoints)
    // Of all of it, 0 to 1. A step that turns up in the middle or begins anew never takes it back
    property real progress: 0
    property var progressOf: null
    readonly property real counted: root.running ? Sums.share(root.stages, root.stepProgress) : 0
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
        return left < 60 ? Tr.tr("less than a minute left") : Tr.tr("about %1 min left").arg(Math.ceil(left / 60));
    }

    // The window that shows the run
    property bool showing: false

    function stageText(key: string): string {
        return ({
                muda: Tr.tr("Muda"),
                parts: Tr.tr("Muda's part for the system"),
                mend: Tr.tr("Repairing the last update"),
                point: Tr.tr("Restore point"),
                lists: Tr.tr("Reading the lists"),
                download: Tr.tr("Download"),
                install: run.kind === "undo" ? Tr.tr("Putting back") : Tr.tr("Installation"),
                finish: Tr.tr("Finishing"),
                back: Tr.tr("Bringing the old state back"),
                aur: Tr.tr("Programs from the AUR"),
                flatpak: Tr.tr("Flatpak programs"),
                fit: Tr.tr("Fitting Muda to the new system"),
                check: Tr.tr("Checking that everything loads")
            })[key] ?? key;
    }

    readonly property string stepText: ({
            password: Tr.tr("Waiting for your password"),
            parts: Tr.tr("Renewing Muda's part for the system"),
            mend: Tr.tr("Repairing the last update, it was cut off"),
            point: Tr.tr("Making a restore point"),
            lists: Tr.tr("Reading the lists"),
            keys: Tr.tr("Renewing the keys"),
            download: Tr.tr("Downloading"),
            install: root.run.kind === "undo" ? Tr.tr("Putting back") : Tr.tr("Installing"),
            drivers: Tr.tr("Fetching the driver of the graphics card. On a slow connection this takes many minutes"),
            finish: Tr.tr("Finishing"),
            back: Tr.tr("Bringing the old state back"),
            build: Tr.tr("Building")
        })[run.phase] ?? ({
            muda: Tr.tr("Updating Muda first. This takes some minutes"),
            aur: Tr.tr("Programs from the AUR"),
            flatpak: Tr.tr("Flatpak programs"),
            fit: Tr.tr("Fitting Muda to the new system"),
            check: Tr.tr("Checking that everything loads")
        })[run.step] ?? Tr.tr("Starting")

    // What did not work in a run that went on: [text]
    readonly property var leftovers: run.kind === "rest" ? (run.missing ?? []).length > 0 ? [Tr.tr("Not available any more: %1.").arg(run.missing.join(", "))] : [] : run.state !== "done" ? [] : [...(run.old ? [Tr.tr("Muda's part for the system stayed as it was: %1").arg(run.old)] : []), ...(run.steps ?? []).filter(s => s.state === "failed").map(s => root.run.kind === "muda" && s.name === "system" ? Tr.tr("The desktop is updated. Muda's part for the system stayed as it was: %1").arg(s.error === "parts" ? s.detail : root.explain(s.error, s.detail)) : `${({ muda: "Muda", system: "Muda", aur: Tr.tr("AUR"), flatpak: Tr.tr("Flatpak"), fit: "Muda", check: "Muda" })[s.name] ?? s.name}: ${root.explain(s.error, s.detail)}`)]

    // --- Restore points ---
    readonly property var points: ways.known ?? []
    readonly property bool hasPoints: (ways.kind ?? "none") !== "none"
    readonly property string waysText: root.hasPoints ? Tr.tr("Before each update the system is saved with %1. Your own files are not part of it").arg(ways.kind) : ways.file && ways.file !== "btrfs" ? Tr.tr("This disk uses %1, which cannot save states of the system. The older packages are kept, to go back with them").arg(ways.file) : Tr.tr("No program for restore points is set up (snapper or timeshift). The older packages are kept, to go back with them")
    readonly property string menuText: ({
            on: Tr.tr("Restore points are in the menu when the computer starts (GRUB)"),
            limine: Tr.tr("Restore points are in the menu when the computer starts (Limine)"),
            off: Tr.tr("Restore points can be in the menu when the computer starts")
        })[ways.menu] ?? Tr.tr("This boot loader does not show restore points; go back from here")
    readonly property string undoText: undo.count === 0 ? Tr.tr("There is no update to undo") : undo.missing.length > 0 ? Tr.trN("Not possible: %n older package is no longer on this computer", "Not possible: %n older packages are no longer on this computer", undo.missing.length) : Tr.trN("%n package back to the version before %1", "%n packages back to the version before %1", undo.count).arg(root.dayText(undo.at))

    // --- Choices ---
    readonly property var everyChoices: [
        { text: Tr.tr("Only when I ask"), value: 0 },
        { text: Tr.tr("Every day"), value: 1 },
        { text: Tr.tr("Every week"), value: 7 }
    ]
    readonly property var hourChoices: Array.from({ length: 24 }, (_, h) => ({ text: root.clock?.time(new Date(2000, 0, 1, h)) ?? "", value: h }))
    readonly property string mudaText: {
        if (!muda.release)
            return Tr.tr("Runs from its source here, so it does not update itself");
        if (root.buildsMuda)
            return Tr.tr("Building and checking the new version. This takes some minutes");
        if (root.newMuda)
            return [Tr.tr("Version %1 is there").arg(root.newMuda.to), root.newMuda.signed === "yes" ? Tr.tr("signed") : root.newMuda.signed === "no" ? Tr.tr("the signature is wrong, it is not installed") : Tr.tr("not signed, checked by its checksums"), root.wentBack ? Tr.tr("you went back from it, so it does not come by itself") : ""].filter(Boolean).join(" · ");
        return Tr.tr("Version %1").arg(muda.version || muda.release);
    }

    function dayText(seconds: real): string {
        return new Date(seconds * 1000).toLocaleDateString(Qt.locale(), Locale.ShortFormat);
    }

    function timeText(seconds: real): string {
        const day = new Date(seconds * 1000);
        const time = root.clock?.time(day) ?? "";
        return day.toDateString() === new Date().toDateString() ? Tr.tr("Today, %1").arg(time) : `${root.dayText(seconds)}, ${time}`;
    }

    function sizeText(bytes: real): string {
        return Size.wordsOrNone(bytes);
    }

    function roomText(need: real, free: real): string {
        return Tr.tr("This needs %1 on the disk, and only %2 are free.").arg(root.sizeText(need)).arg(root.sizeText(free) || "0 MB");
    }

    function versions(p: var): string {
        return p.from ? `${p.from} → ${p.to}` : p.to;
    }

    function brokenText(b: var): string {
        return ({
                libs: Tr.tr("Libraries are gone: %1.").arg(b.name),
                safe: Tr.tr("The desktop started with less, because it failed before."),
                module: Tr.tr("The module %1 does not start.").arg(b.name),
                part: Tr.tr("%1 does not load.").arg(b.name),
                shell: Tr.tr("The program of the desktop does not start.")
            })[b.kind] ?? b.name;
    }

    // A word of updates.py, or the text of a program
    function explain(word: string, detail: string): string {
        const room = word === "space" ? /^(\d+) (\d+)$/.exec(detail) : null;
        if (room)
            return root.roomText(Number(room[1]), Number(room[2]));
        return ({
                cancelled: Tr.tr("The password was not given."),
                refused: Tr.tr("The password was not given."),
                locked: Tr.tr("Another program is installing now. Try again when it is done."),
                battery: Tr.tr("The battery is too low. Plug in the charger first."),
                news: Tr.tr("Read the news of Arch first."),
                busy: Tr.tr("It is already working."),
                offline: Tr.tr("The servers could not be reached."),
                space: Tr.tr("There is not enough space on the disk."),
                half: Tr.tr("The disk got full in the middle. Make room and update again: that finishes it first."),
                conflict: Tr.tr("Two packages exclude each other, and one has to be chosen by hand: %1").arg(detail),
                files: Tr.tr("Files that belong to no package are in the way: %1").arg(detail),
                keys: Tr.tr("A signature is not right."),
                depends: Tr.tr("Something installed needs an older version: %1").arg(detail),
                point: Tr.tr("The restore point could not be made, so the update did not start. %1").arg(detail),
                contrib: Tr.tr("Needs the packages pacman-contrib and fakeroot."),
                drivers: Tr.tr("The driver could not be installed. %1").arg(detail),
                polkit: Tr.tr("Needs the package polkit."),
                rootcopy: Tr.tr("The part for the administrator is not on this computer yet. Once, in a terminal: muda root-copy"),
                interrupted: Tr.tr("It was cut off."),
                nopoint: Tr.tr("This restore point is gone."),
                home: Tr.tr("Here your own files are part of the system's restore points and would go back too. Undo the last update instead."),
                boot: Tr.tr("The kernel lies outside the restore points and would not fit. Undo the last update instead."),
                layout: Tr.tr("The disk is arranged in a way that is not known here. Use the menu when the computer starts."),
                missing: Tr.tr("These older packages are no longer on this computer: %1").arg(detail),
                nothing: Tr.tr("There is no update to undo."),
                newer: Tr.tr("There was another update meanwhile. Look what it is now, then choose again."),
                byhand: Tr.tr("This file can lock you out. Change it by hand."),
                parts: Tr.tr("Muda's part for the system could not be renewed; the one of now stays. %1").arg(detail),
                rebuild: Tr.tr("Muda could not be fitted to the new system; the old build stays. %1").arg(detail),
                muda: Tr.tr("Muda could not be updated; the version of now stays. %1").arg(detail)
            })[word] ?? (detail || word || "");
    }

    function heard(said: var): void {
        root.error = said.ok ? "" : root.explain(said.error, said.detail ?? "");
    }

    // --- Wishes ---
    function ask(args: var, then: var, by = helper): void {
        root.error = "";
        by.call(args, said => {
            root.heard(said);
            root.load();
            then?.(said);
        }, null);
    }

    function load(then = null): void {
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
            then?.();
        }, null);
    }

    function refresh(): void {
        root.stillOld?.refresh();
        if (!root.running)
            root.load();
    }

    function look(): void {
        root.haveSeen();
        root.error = "";
        root.lookNow(() => root.load(), true);
    }

    function setBeta(on: bool): void {
        root.haveSeen();
        root.ask(["channel", on ? "beta" : "stable"], null, looker);
    }

    function lookNow(then: var, manual = false): void {
        if (root.looking)
            return;
        root.unanswered = [];
        looker.call(manual ? ["look", "manual"] : ["look"], said => {
            root.unanswered = [];
            root.heard(said);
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
        if (root.running || starter.busy)
            return;
        root.error = "";
        root.seenNow = false;
        root.broken = null;
        root.showing = args[1] !== "alone";
        starter.call(["--fork", "--wait", "python3", root.program, "run", ...args], said => {
            root.heard(said);
            progressFile.reload();
            root.load();
        }, null);
    }

    function install(): void {
        if (!root.canInstall)
            return;
        root.stopLooking();
        root.start(root.packages > 0 ? [] : ["muda"]);
    }

    // at, release: what the person was asked about
    function undoLast(at: real): void {
        root.start(["undo", String(at)]);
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
        root.ask(["firmware", id], null, slow);
    }

    function updateMuda(): void {
        root.stopLooking();
        root.start(["muda"]);
    }

    function mudaBack(release: string): void {
        root.ask(["muda-back", release], null, slow);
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

    function makeRoom(): void {
        root.showing = false;
        WindowFactory.openPage("storage");
    }

    function dismiss(): void {
        root.haveSeen();
        root.broken = null;
    }

    function restartNow(): void {
        Leaving.leave("reboot");
    }

    function tryRest(): void {
        root.showing = false;
        const start = root.restHeld ? ["/usr/lib/muda/current/bin/muda", "finish", "--root", "anyway"] : ["systemctl", "start", "--no-block", "muda-finish.service"];
        Quickshell.execDetached(["pkexec", ...start]);
    }

    function followRest(now: var): void {
        const before = root.rest.state ?? "";
        root.rest = now;
        waiting.running = now.state === "waiting" && !["locked", "metered"].includes(now.error) && !waiting.told;
        if (now.state === "working")
            root.run = { kind: "rest", state: "working", step: "system", phase: now.step, steps: [{ name: "system", state: "now" }], name: now.name, done: now.done, total: now.total, point: now.point };
        else if (before === "working")
            root.run = { kind: "rest", state: now.state === "failed" ? "failed" : "done", steps: [{ name: "system", state: now.state === "failed" ? "failed" : "done" }], error: now.error, detail: now.detail, missing: now.missing, restart: now.restart };
        if (root.restHeld && !waiting.toldCost) {
            waiting.toldCost = true;
            root.say(Tr.tr("Something is still missing"), Tr.tr("Programs and drivers wait for another network, this one counts what it loads."), Tr.tr("Load now anyway"), "again");
        }
        if (before === now.state)
            return;
        if (now.state === "waiting" && root.showing && before === "working")
            root.showing = false;
        if (now.state === "working")
            root.say(Tr.tr("Installing the rest"), Tr.tr("Programs and drivers that had to wait for the internet. You can go on working."), Tr.tr("Show"), "rest");
        else if (now.state === "failed")
            root.say(Tr.tr("The rest could not be installed"), root.explain(now.error, now.detail), Tr.tr("Try again"), "again");
        else if (now.state === "done" && (before || now.restart))
            root.say(Tr.tr("Everything is installed"), [...root.leftovers, now.restart ? Tr.tr("Restart to use all of it.") : ""].filter(Boolean).join(" "), now.restart ? Tr.tr("Restart now") : Tr.tr("Show"), now.restart ? "restart" : "rest");
    }

    // --- By itself ---

    // Days between two looks. Muda that keeps itself new needs one a day, also when nobody wants to hear of the rest
    readonly property real every: root.settings.every > 0 ? root.settings.every : root.settings.autoMuda && root.muda.release ? 1 : 0

    function nextLook(now: date): real {
        return Math.max(((root.found.at ?? 0) + root.every * 86400) * 1000, root.triedAt + 3600000, Sums.quietUntil(root.settings, now));
    }

    function dueAt(now: date): real {
        return root.pending ? Sums.quietUntil(root.settings, now) : root.nextLook(now);
    }

    function plan(): void {
        next.stop();
        if (!(root.every > 0))
            return;
        // Five minutes after the start at the soonest; a timer cannot wait longer than 24 days
        next.interval = Math.min(Math.max(root.dueAt(new Date()) - Date.now(), 300000), 86400000);
        next.start();
    }

    property real triedAt: 0

    onWaitsChanged: {
        if (!root.waits && root.ready)
            root.plan();
    }

    onPendingChanged: {
        if (root.pending && root.ready)
            root.plan();
    }

    function loadMuda(): void {
        const unread = root.run.state === "failed" && !root.run.alone && !root.seen;
        if (root.comesAlone && !root.metered && !root.state.low && !unread)
            root.start(["muda", "alone"]);
    }

    function byItself(): void {
        if (root.waits)
            return;
        const now = new Date();
        if (root.busy || root.dueAt(now) > now.getTime()) {
            root.plan();
            return;
        }
        if (root.nextLook(now) > now.getTime()) {
            root.loadMuda();
            return;
        }
        root.triedAt = now.getTime();
        const count = () => root.packages + (root.mudaWaits && (root.metered || !root.settings.autoMuda) ? 1 : 0);
        const before = count();
        root.lookNow(() => root.load(() => {
                if ((root.settings.every > 0 || root.metered && root.comesAlone) && count() > 0 && count() !== before || root.newsHolds)
                    root.say(root.headline, root.sentence, Tr.tr("Show"), "show");
                root.loadMuda();
            }));
    }

    SystemClock {
        id: minutes

        enabled: root.buildsMuda
        precision: SystemClock.Minutes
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
                root.say(Tr.tr("Something of the desktop does not load"), root.broken.map(b => root.brokenText(b)).slice(0, 3).join(" "), Tr.tr("Go back"), "show");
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
            const said = Json.read(text(), null, "finish.json");
            if (said)
                root.followRest(said);
        }
    }

    // Wi-Fi needs a moment after the sign-in: only who stays without internet is told
    Timer {
        id: waiting

        property bool told: false
        property bool toldCost: false

        interval: 60000
        onTriggered: {
            waiting.told = true;
            root.say(Tr.tr("Something is still missing"), [root.rest.drivers ? Tr.tr("The driver of the graphics card comes by itself as soon as it can be fetched.") : "", (root.rest.choices ?? []).length > 0 || !root.rest.drivers ? Tr.tr("Your programs come by themselves as soon as they can be fetched.") : ""].filter(Boolean).join(" "), "", "");
        }
    }

    property string stateBefore: ""

    onRunChanged: {
        root.loadedFrom = root.run.phase !== "download" ? null : root.loadedFrom ?? [Date.now(), root.run.done];
        // It has its own messages, see followRest
        if (root.run.kind === "rest") {
            root.stateBefore = root.run.state;
            return;
        }
        // Only from `run`: what hangs on it may still have its old value here
        const working = root.run.state === "working";
        // The desktop started again in the middle of it
        if (working && root.stateBefore === "" && !root.run.alone)
            root.showing = true;
        const ended = root.stateBefore === "working" && root.run.state && !working;
        const newMuda = root.run.state === "done" && (root.run.steps ?? []).some(s => s.name === "muda" && s.state === "done");
        const { state, alone, kind, changed } = root.run;
        if (ended && ["install", "undo"].includes(kind) && (state === "done" || changed) && root.stillOld)
            root.stillOld.look(() => root.sayEnd(state, alone, newMuda));
        else if (ended)
            root.sayEnd(state, alone, newMuda);
        if (root.run.state)
            root.stateBefore = root.run.state;
        if (root.run.state === "done" && root.run.broken?.length > 0 && !root.seen)
            root.broken = root.run.broken;
    }

    readonly property string folder: `${Paths.modules}/updates`
    readonly property string program: `${root.folder}/updates.py`
    readonly property string stateFolder: `${Paths.kept}/updates`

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
    HelperProcess {
        id: starter

        script: "setsid"
    }

    FileView {
        id: progressFile

        path: root.ready ? `${root.stateFolder}/run.json` : ""
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: root.run = Json.read(text(), root.run, "run.json")
    }

    Notices {
        id: notices

        app: Tr.tr("Updates")
    }

    // The new one takes the place of the one before
    function say(title: string, text: string, action: string, name: string): void {
        notices.takeBack("updates");
        notices.tell(title, text, "system-software-update", {
            about: "updates",
            buttons: action ? [[name, action]] : [],
            pressed: chosen => {
                if (root.locked)
                    return;
                if (chosen === "show")
                    WindowFactory.openPage("updates");
                else if (chosen === "rest")
                    root.showing = true;
                else if (chosen === "restart")
                    root.restartNow();
                else if (chosen === "again")
                    root.tryRest();
            }
        });
    }

    function sayEnd(state: string, alone: bool, newMuda: bool): void {
        const old = root.stillOld?.text ?? "";
        if (newMuda)
            root.say(Tr.tr("Muda was updated"), [Tr.tr("The new version is used after the next sign in. You can go back to the one before."), old].filter(Boolean).join(" "), Tr.tr("Show"), "show");
        else if (!root.showing && !alone)
            root.say(state === "done" ? Tr.tr("The update is done") : Tr.tr("That did not work"), old, Tr.tr("Show"), "show");
    }

    Component.onCompleted: root.load()
}
