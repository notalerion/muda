// SPDX-License-Identifier: GPL-3.0-or-later
// Shut down or sleep at a time, or when a film or a program ends.
// New: looked at ScheduleShutdown of logind (knows no sleep and no film, asks no window, goes on after waking up:
// https://www.freedesktop.org/software/systemd/man/latest/org.freedesktop.login1.html) and Power.keepAwake
pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Services.Mpris
import Quickshell.Wayland
import Caelestia.Models
import Caelestia.I18n
import Caelestia.Services
import qs.profiles.services
import qs.services
import qs.utils

Singleton {
    id: root

    readonly property var actions: [
        { text: Tr.tr("Shut down"), value: "poweroff" },
        ...(Power.canSuspend ? [{ text: Tr.tr("Sleep"), value: "sleep" }] : [])
    ]
    // What a time that is chosen next is for
    property string wanted: "poweroff"

    // { what, at: ms since 1970, span: "in an hour" and not "at 23:30" }, { what, film, name }, { what, program, name } or { what, copy: true }; {} is off
    readonly property var wish: {
        const w = kept.stored ?? {};
        return w.session === root.sessionName && ["poweroff", "sleep"].includes(w.what) ? w : ({});
    }
    readonly property bool on: root.wish.what !== undefined
    readonly property string what: root.wish.what ?? root.wanted
    readonly property real at: Number(root.wish.at) || 0
    readonly property string sessionName: Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE") ?? ""

    // "": it is not time yet; "waiting" for an update or a copy; "counting" the last minute
    property string state: ""
    readonly property int countFrom: 60
    readonly property alias count: seconds.left
    property int minutes: -1
    property bool asleep: false
    readonly property bool updating: PowerManager.inhibitors.some(i => i.who === "Muda")
    readonly property bool copying: root.what === "poweroff" && Copies.running
    readonly property bool heldUp: root.updating || root.copying
    readonly property bool waitsForCopy: root.state === "" ? root.wish.copy === true : root.state === "waiting" && !root.updating

    readonly property string left: root.state === "" && root.at > 0 ? Power.shortTime(root.minutes) : ""
    readonly property string status: {
        if (!root.on)
            return Tr.tr("Off");
        const off = root.what === "poweroff";
        if (root.state !== "counting" && (root.wish.copy || root.state === "waiting" && !root.updating))
            return off ? Tr.tr("Shuts down when the copy is done") : Tr.tr("Sleeps when the copy is done");
        if (root.state === "waiting")
            return off ? Tr.tr("Shuts down when the update is done") : Tr.tr("Sleeps when the update is done");
        if (root.at > 0)
            return (off ? Tr.tr("Shuts down at %1") : Tr.tr("Sleeps at %1")).arg(Tr.formatDateTime(new Date(root.at), Units.twelveHourClock ? "hh:mm a" : "hh:mm"));
        return (off ? Tr.tr("Shuts down when %1 ends") : Tr.tr("Sleeps when %1 ends")).arg(root.wish.name);
    }

    readonly property var times: [
        { text: Tr.tr("30 minutes"), value: "30" },
        { text: Tr.tr("1 hour"), value: "60" },
        { text: Tr.tr("2 hours"), value: "120" }
    ]

    // The one of the choices that holds; null for a time, whose end `status` says
    readonly property var chosen: !root.on ? "off" : root.wish.copy ? "copy" : root.wish.film ? `film:${root.wish.film}` : root.wish.program ? `program:${root.wish.program}` : null

    // A function, so that the windows are only looked through where a page shows them
    function choices(): var {
        const films = Players.heardHere.map(p => ({ text: Tr.tr("When %1 ends").arg(root.filmName(p)), value: `film:${p.dbusName}` }));
        const kinds = [...new Set(Leaving.windows().map(w => w.kind))].filter(Boolean).slice(0, 12);
        const copy = Copies.running || root.wish.copy ? [{ text: Tr.tr("When the copy is done"), value: "copy" }] : [];
        return [{ text: Tr.tr("Off"), value: "off" }, ...root.times, ...copy, ...films, ...kinds.map(kind => ({ text: Tr.tr("When %1 is closed").arg(root.programName(kind)), value: `program:${kind}` }))];
    }

    function plain(name: string): string {
        return name.replace(/[<>&]/g, "");
    }

    function filmName(player: MprisPlayer): string {
        const name = root.plain(player.trackTitle || Players.getIdentity(player));
        return name.length > 40 ? `${name.slice(0, 39)}…` : name;
    }

    function programName(kind: string): string {
        return root.plain(ProgramFiles.heuristicLookup(kind)?.name || kind);
    }

    function choose(value: string): void {
        const cut = value.indexOf(":");
        const id = value.slice(cut + 1);
        if (value === "off")
            root.cancel();
        else if (value === "copy")
            root.begin({ copy: true });
        else if (cut < 0)
            root.begin({ at: Date.now() + Number(value) * 60000, span: true });
        else if (value.startsWith("program:"))
            root.begin({ program: id, name: root.programName(id) });
        else {
            const player = Players.list.find(p => p.dbusName === id);
            if (player)
                root.begin({ film: id, name: root.filmName(player) });
        }
    }

    // "23:30", today or tomorrow. False when it is no time
    function chooseTime(time: string): bool {
        const end = Power.nextTime(time);
        if (end > 0)
            root.begin({ at: end });
        return end > 0;
    }

    function chooseWhat(what: string): void {
        root.wanted = what;
        if (root.on && root.wish.what !== what)
            kept.put(Object.assign({}, root.wish, { what }));
    }

    function begin(when: var): void {
        root.rest();
        kept.put(Object.assign({ what: root.wanted, session: root.sessionName }, when));
    }

    function afterCopy(): void {
        root.wanted = "poweroff";
        root.begin({ copy: true });
    }

    function cancel(): void {
        root.rest();
        kept.put({});
    }

    function stop(title: string, why: string): void {
        root.cancel();
        notices.tell(title, why, "system-shutdown");
    }

    function stayOn(why: string): void {
        root.stop(root.what === "poweroff" ? Tr.tr("The computer did not shut down") : Tr.tr("The computer did not go to sleep"), why);
    }

    function rest(): void {
        root.state = "";
        seconds.left = 0;
        watch.misses = 0;
        watch.title = "";
        watch.endsAt = 0;
    }

    onWishChanged: root.look()

    // Too late by more than a moment: the computer slept or the clock was set, and nobody expects it any more
    function look(late = 120000): void {
        next.stop();
        if (root.wish.what)
            root.wanted = root.wish.what;
        const wishedAt = Number(root.wish.at) || 0;
        if (wishedAt === 0 || root.asleep || root.state !== "")
            return;
        const left = wishedAt - Date.now();
        root.minutes = Math.max(0, Math.ceil(left / 60000));
        if (left < -late) {
            root.giveUp();
        } else if (left <= root.countFrom * 1000) {
            root.due();
        } else {
            next.wait(left, root.countFrom * 1000);
        }
    }

    function giveUp(): void {
        root.stop(root.what === "poweroff" ? Tr.tr("Shutting down later is off") : Tr.tr("Sleeping later is off"), Tr.tr("The computer slept or its clock was changed meanwhile."));
    }

    function due(): void {
        seconds.left = root.heldUp ? 0 : root.countFrom;
        root.state = root.heldUp ? "waiting" : "counting";
    }

    onHeldUpChanged: {
        if (!root.heldUp && root.state === "waiting")
            root.due();
    }

    function act(): void {
        if (root.heldUp) {
            root.state = "waiting";
            return;
        }
        const off = root.what === "poweroff";
        root.cancel();
        if (!off)
            root.sleep(Tr.tr("The computer did not go to sleep"), "");
        else if (Leaving.state === "")
            Leaving.leaveUnforced("poweroff");
    }

    function sleep(title: string, why: string): void {
        // A cookie is a wish of a film or browser, which logind does not know
        const blocker = PowerManager.inhibitors.find(i => i.sleep && i.who !== Power.blockName && !(i.cookie > 0));
        const stays = blocker ? Tr.tr("%1 keeps it awake.").arg(Power.programName(blocker.who)) : Power.canSuspend ? "" : Tr.tr("It stays on.");
        const text = [why, stays || (why ? Tr.tr("It sleeps instead, nothing is lost.") : "")].filter(Boolean).join(" ");
        if (text)
            notices.tell(title, text, "system-shutdown");
        if (!stays)
            Power.act("sleep", true);
    }

    Kept {
        id: kept

        name: "later"
        folder: `${Quickshell.env("XDG_RUNTIME_DIR")}/muda`
    }

    Notices {
        id: notices

        app: Tr.tr("Power")
    }

    MinuteTimer {
        id: next

        onTriggered: root.look()
    }

    Timer {
        id: watch

        property int misses: 0
        property string title: ""
        property real endsAt: 0

        function filmOver(): bool {
            const p = Players.list.find(p => p.dbusName === root.wish.film);
            if (!p || p.playbackState === MprisPlaybackState.Stopped)
                return true;
            const timed = p.lengthSupported && p.positionSupported && p.length > 0;
            if (!p.isPlaying)
                return timed && p.position >= p.length - 3;
            if (watch.title !== "" && p.trackTitle !== watch.title && watch.endsAt > 0 && Date.now() >= watch.endsAt - 120000)
                return true;
            watch.title = p.trackTitle;
            watch.endsAt = timed ? Date.now() + (p.length - p.position) / (p.rate || 1) * 1000 : 0;
            return false;
        }

        interval: 5000
        repeat: true
        running: root.on && root.at === 0 && root.state === "" && !root.asleep
        onTriggered: {
            const over = root.wish.copy ? !Copies.running : root.wish.film ? watch.filmOver() : !Leaving.windows().some(w => w.kind === root.wish.program);
            watch.misses = over ? watch.misses + 1 : 0;
            if (watch.misses < 4)
                return;
            if (root.wish.copy && !Copies.seen)
                root.stayOn(Tr.tr("It could not be seen how the copy ended."));
            else
                root.due();
        }
    }

    Timer {
        id: still

        readonly property int minutesForOnePercent: 60

        interval: still.minutesForOnePercent * 60000
        running: root.waitsForCopy && !root.asleep
        onTriggered: root.stayOn(Tr.tr("The copy does not go on. Look at it in Files."))
    }

    Connections {
        function onProgressChanged(): void {
            if (still.running)
                still.restart();
        }

        function onBroke(): void {
            if (Leaving.question === "copy") {
                Leaving.cancel();
                notices.tell(Tr.tr("The computer did not shut down"), Tr.tr("A copy was not finished. Look at it in Files."), "system-shutdown");
            } else if (root.on && (root.wish.copy || root.state !== "" && root.what === "poweroff")) {
                root.stayOn(Tr.tr("A copy was not finished. Look at it in Files."));
            }
        }

        target: Copies
    }

    Countdown {
        id: seconds

        onOver: root.act()
    }

    IdleMonitor {
        id: handOnLock

        enabled: root.state === "counting" && SessionManager.locked
        respectInhibitors: false
        timeout: 1
        onIsIdleChanged: {
            if (!isIdle && root.state === "counting" && SessionManager.locked)
                root.cancel();
        }
    }

    Connections {
        function onAboutToSleep(): void {
            root.asleep = true;
            next.stop();
            if (root.on && (root.at === 0 || root.state !== ""))
                root.giveUp();
        }

        function onResumed(): void {
            root.asleep = false;
            root.look(0);
        }

        function onClockChanged(): void {
            if (root.asleep || !next.running)
                return;
            if (root.wish.span)
                kept.put(Object.assign({}, root.wish, { at: next.endNow() }));
            else
                root.look();
        }

        target: SessionManager
    }

    Connections {
        function onStayed(why: string, kinds: var): void {
            const title = Tr.tr("The computer did not shut down");
            if (why === "open")
                root.sleep(title, Tr.tr("Still open: %1.").arg([...new Set(kinds.map(root.programName))].join(", ")));
            else if (why === "signedIn")
                root.sleep(title, Leaving.signedInText(kinds));
            else
                notices.tell(title, why === "refused" ? Tr.tr("The system refused it: somebody else is signed in, or a program holds it.") : Tr.tr("It could not be seen which programs are open."), "system-shutdown");
        }

        target: Leaving
    }
}
