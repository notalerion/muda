pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Notifications
import Caelestia
import Caelestia.Config
import Caelestia.I18n
import Caelestia.Models
import Caelestia.Services
import Caelestia.State
import qs.profiles.services
import qs.services
import qs.utils
import "senders.js" as Senders

Singleton {
    id: root

    readonly property alias store: store
    readonly property alias list: store.notifs
    readonly property alias groups: store.groups

    readonly property string fullScreenNames: Hypr.monitors.values.filter(m => Hypr.hasFullscreenWindowOnWs(m?.activeWorkspace ?? null)).map(m => m.name).join("\n")
    readonly property var fullScreens: root.fullScreenNames.split("\n").filter(Boolean)
    readonly property bool overFullscreen: Number(GlobalConfig.notifs.fullscreen) === NotifsFullscreen.On
    // The names of the screens where the style draws popups, null: on each
    property var usualScreens: null
    readonly property var popupScreens: {
        const all = (root.usualScreens ? Quickshell.screens : Screens.screens).map(s => s.name);
        const usual = root.usualScreens ? all.filter(name => root.usualScreens.includes(name)) : all;
        const free = all.filter(name => !root.fullScreens.includes(name));
        const both = usual.filter(name => free.includes(name));
        if (both.length > 0)
            return both;
        return free.length > 0 ? free.slice(0, 1) : root.overFullscreen ? usual : [];
    }
    readonly property bool reachesFreeScreen: root.popupScreens.some(name => !root.fullScreens.includes(name))
    // { id: names of screens } of popups that came while a screen was full; the others are where they always are
    property var placed: ({})

    function hasFullscreen(): bool {
        return root.fullScreens.length > 0;
    }

    function keep(notice: var, shown: bool, chosen: bool): var {
        const kept = store.add(notice, shown, chosen);
        if (shown && !chosen && root.hasFullscreen()) {
            const ids = new Set([...store.notifs].map(n => String(n.id)));
            const there = Object.keys(root.placed).filter(id => ids.has(id));
            root.placed = there.reduce((all, id) => Object.assign(all, { [id]: root.placed[id] }), { [String(kept.id)]: root.popupScreens });
        }
        return kept;
    }

    property var quietReasons: []
    property var liftedReasons: []
    // What came while it was quiet and nobody has looked at yet: [{ id, reason }], "" is by hand
    property var missed: []
    readonly property var holding: root.quietReasons.filter(r => !root.liftedReasons.includes(r))
    readonly property bool held: root.holding.length > 0
    readonly property bool quiet: PersistentState.doNotDisturb || root.held

    signal cleared()
    signal swept()

    property var leaving: []

    function sweep(notices: var): void {
        root.leaving = [...new Set([...root.leaving, ...notices])];
        if (sweeping.running)
            return;
        sweeping.start();
        root.sweepSome();
    }

    function sweepSome(): void {
        root.leaving = root.leaving.filter(n => root.list.includes(n));
        const group = root.groups.find(g => g.notifs.some(n => root.leaving.includes(n)));
        if (!group) {
            sweeping.stop();
            root.leaving = [];
            root.swept();
            return;
        }
        const notices = group.notifs.filter(n => root.leaving.includes(n));
        sweeping.interval = notices.length > 30 ? 5 : Math.max(15, Math.min(80, 69.8 - 12.3 * Math.log(root.list.length)));
        for (const n of notices.slice(0, 30))
            n.dismiss();
    }

    Timer {
        id: sweeping

        repeat: true
        onTriggered: root.sweepSome()
    }

    function clear(): void {
        root.cleared();
        store.clear();
    }

    function setQuiet(on: bool): void {
        const byItself = root.quietReasons.length > 0;
        root.liftedReasons = on ? [] : root.quietReasons;
        PersistentState.doNotDisturb = on && (!byItself || PersistentState.doNotDisturb);
    }

    function comesThrough(urgency: int, hints: var): bool {
        return urgency === NotificationUrgency.Critical || String(hints?.["category"] ?? "").startsWith("call");
    }

    function shouldShowPopup(notice: var, chosen: bool): bool {
        return !ShellState.anySidebarOpen() && root.mayDisturb(notice, chosen);
    }

    function mayDisturb(notice: var, chosen: bool): bool {
        return !root.quiet || chosen || !PersistentState.doNotDisturb && root.comesThrough(notice.urgency, notice.hints);
    }

    function chosenToDisturb(choice: var, hints: var): bool {
        return choice.on && choice.through && !NoticeFlash.watched && !root.sentByScript(hints);
    }

    // notify-send and the like can give any name; who hides its process cannot be told
    function sentByScript(hints: var): bool {
        const process = root.program(hints).toLowerCase();
        return process !== "" && root.kinds.find(k => k.id === "script").from.test(process);
    }

    readonly property int pauseBetweenShares: 3000

    onQuietReasonsChanged: {
        if (root.liftedReasons.some(r => !root.quietReasons.includes(r)))
            reasonsOver.restart();
        else
            reasonsOver.stop();
    }

    Timer {
        id: reasonsOver

        interval: root.pauseBetweenShares
        onTriggered: root.liftedReasons = root.liftedReasons.filter(r => root.quietReasons.includes(r))
    }

    readonly property bool mayTellMissed: root.missed.length > 0 && !root.quiet && !SessionManager.locked && !NoticeFlash.watched && root.reachesFreeScreen

    Timer {
        interval: root.pauseBetweenShares
        running: root.mayTellMissed
        onTriggered: root.tellMissed()
    }

    readonly property bool listOpen: ShellState.anySidebarOpen()
    onListOpenChanged: root.forgetMissed()

    function forgetMissed(): void {
        root.missed = [];
    }

    function stillThere(missed: var): var {
        const ids = new Set([...store.notifs].map(n => n.id));
        return missed.filter(m => ids.has(m.id));
    }

    function tellMissed(): void {
        const missed = root.stillThere(root.missed);
        root.forgetMissed();
        if (missed.length === 0)
            return;
        const ids = new Set(missed.map(m => m.id));
        const names = [...new Set([...store.notifs].filter(n => ids.has(n.id)).map(n => n.appName))];
        const reason = missed.every(m => m.reason === missed[0].reason) ? missed[0].reason : "";
        missedNotices.tell(root.missedTitle(missed.length, reason), names.slice(0, root.mostNames).join(", ") + (names.length > root.mostNames ? ", …" : ""), "preferences-desktop-notification", {
            options: ["-e", "-h", "boolean:suppress-sound:true"],
            buttons: [["default", Tr.tr("Open")]],
            pressed: () => ShellState.forActive().sidebar = true
        });
    }

    readonly property int mostNames: 5

    function missedTitle(count: int, reason: string): string {
        const words = ({
                record: count === 1 ? Tr.tr("1 notice while you were recording") : Tr.tr("%1 notices while you were recording").arg(count),
                share: count === 1 ? Tr.tr("1 notice while you were sharing") : Tr.tr("%1 notices while you were sharing").arg(count),
                game: count === 1 ? Tr.tr("1 notice while you were playing") : Tr.tr("%1 notices while you were playing").arg(count),
                time: count === 1 ? Tr.tr("1 notice in the quiet time") : Tr.tr("%1 notices in the quiet time").arg(count)
            });
        return words[reason] ?? (count === 1 ? Tr.tr("1 notice came meanwhile") : Tr.tr("%1 notices came meanwhile").arg(count));
    }

    Notices {
        id: missedNotices

        app: Tr.tr("Notifications")
    }

    // --- Every notice gets a name people know and an icon that exists, here for all styles ---

    // Parts of the system. from: how they call themselves, words: what their text is about, in the languages we have,
    // quietable: the user may turn it off; the others warn, or pass on what many programs say
    readonly property var kinds: [
        { id: "memory", name: Tr.tr("Memory"), icons: ["memory", "device-memory", "utilities-system-monitor"], from: /^(oom[-_]?notifier|linux kernel|earlyoom|systemd-oomd|nohang)$/, words: /low memory|out of memory|memory shortage|poca memoria|falta de memoria|escasez de memoria|pouca mem[oó]ria|falta de mem[oó]ria/ },
        { id: "bluetooth", quietable: true, name: Tr.tr("Bluetooth"), icons: ["preferences-system-bluetooth", "bluetooth"], from: /^(bluedevil|blueman.*|blueberry.*)$/, words: /bluetooth/ },
        { id: "usb", quietable: true, name: Tr.tr("USB"), icons: ["drive-removable-media-usb", "drive-removable-media"], from: /^(devicenotifications?|udiskie)$/, words: /\busb\b/ },
        { id: "storage", name: Tr.tr("Storage"), icons: ["drive-harddisk"], from: /^(freespacenotifier|org\.kde\.kded\.smart|smartd|smart-notifier)$/, words: /disk space|\bdis[ck]o? (is )?(full|lleno|cheio)|espacio en disco|espaço em disco/ },
        { id: "updates", quietable: true, name: Tr.tr("Updates"), icons: ["system-software-update"], from: /^(packagekit.*|fwupd.*|arch-update|updates?)$/, words: /\bupdates?\b|actualizaci|atualiza/ },
        { id: "battery", name: Tr.tr("Battery"), icons: ["battery-low", "battery", "preferences-system-power-management"], from: /^(powerdevil|poweralertd?|batsignal|cbatticon|upower|power)$/, words: /\bbattery|bater[ií]a/ },
        { id: "network", quietable: true, name: Tr.tr("Network"), icons: ["network-wireless", "preferences-system-network", "network-wired"], from: /^(networkmanagement|networkmanager.*|nm-applet|network)$/, words: /\bnetwork|wi-?fi|\bvpn\b|internet|conexi[oó]n de red|\brede\b/ },
        { id: "security", name: Tr.tr("Security"), icons: ["security-high", "preferences-security-firewall"], from: /^(polkit-.*|ksecretd|kwalletd?\d?|firewalld?|security)$/, words: /firewall|password|contraseña|palavra-passe/ },
        { id: "printer", quietable: true, name: Tr.tr("Printer"), icons: ["printer"], from: /^(printmanager|cups.*|system-config-printer.*)$/, words: /\bprinter|impresora|impressora/ },
        { id: "script", name: Tr.tr("Script"), icons: ["utilities-terminal", "text-x-script"], from: /^(notify-send|bash|sh|zsh|fish|python[\d.]*|perl)?$/, words: null },
        { id: "system", name: Tr.tr("System"), icons: ["preferences-system", "applications-system"], from: /^(plasma_workspace|kwin.*|libnotificationmanager|kaccess|ksmserver|xdg-desktop-portal.*|systembus-notify|system notifications|systemd.*|kded\d?)$/, words: null }
    ]

    // A name that exists, "" when there is none
    function firstIcon(names: var): string {
        return names.find(n => Icons.apps.icon(n) !== "") ?? "";
    }

    function kindOf(appName: string, hints: var): var {
        const entryId = String(hints?.["desktop-entry"] ?? "");
        const from = [String(hints?.["x-kde-appname"] ?? ""), entryId.replace(/^org\.kde\./, ""), entryId, appName].map(n => n.trim().toLowerCase()).filter(n => n !== "");
        return from.length === 0 ? root.kinds.find(k => k.id === "script") : root.kinds.find(k => from.some(n => k.from.test(n)));
    }

    // { id, name, within, icon } of who sent it, null when nothing can be chosen for it
    function senderOf(notif: var, said: var): var {
        const who = Senders.identity(notif.appName, notif.body, notif.hints, root.kindOf(notif.appName, notif.hints));
        return who ? { id: who.id, name: Senders.plain(who.page || said.name || notif.appName), within: who.page ? Senders.plain(said.name) : "", icon: said.icon } : null;
    }

    // { kind, name, icon } for what the sender says; hints: only for a new one
    function known(appName: string, appIcon: string, summary: string, body: string, hints: var): var {
        const entryId = String(hints?.["desktop-entry"] ?? "");
        let kind = root.kindOf(appName, hints);
        // Who only passes messages on says little: the text knows more
        if (kind && !kind.words) {
            const text = `${summary}\n${body}`.toLowerCase();
            kind = root.kinds.find(k => k.words?.test(text)) ?? kind;
        }
        if (kind)
            return { kind: kind.id, name: kind.name, icon: root.firstIcon(kind.id === "script" && appIcon ? [appIcon, ...kind.icons] : kind.icons) };
        if (/^(muda|caelestia(-shell)?|quickshell)$/i.test(appName))
            return { kind: "", name: "Muda", icon: root.firstIcon([appIcon, "preferences-system"].filter(n => n)) };

        const entry = entryId ? ProgramFiles.byId(entryId) ?? ProgramFiles.heuristicLookup(entryId) : null;
        // "org.app.thing" and "some-daemon" are names for programs, not for people
        const plain = entry && /^[a-z0-9_.-]+$/.test(appName) ? entry.name : appName;
        let icon = root.firstIcon([appIcon].filter(n => n));
        if (!icon)
            icon = [entry?.icon ?? "", entryId, appName, root.program(hints)].find(n => n !== "" && Icons.apps.app(n) !== "") ?? "";
        if (!icon) {
            const text = `${appName}\n${summary}\n${body}`.toLowerCase();
            icon = root.firstIcon([...(root.kinds.find(k => k.words?.test(text))?.icons ?? []), "preferences-desktop-notification-bell", "dialog-information"]);
        }
        return { kind: "", name: plain, icon };
    }

    // The picture of a notice, "" when it is not there: Qt draws a pink square for those it does not find.
    // The name of an icon instead of a picture says no more than the icon; appIcon null: the icon is enough
    function picture(image: string, appIcon: var): string {
        const themed = /^image:\/\/icon\/([^?]+)/.exec(image);
        if (!themed)
            return image;
        let name = themed[1];
        try {
            name = decodeURIComponent(name);
        } catch (e) {} // a % that is only a %
        if (name.startsWith("/")) {
            pictureFile.path = name;
            const there = pictureFile.data().byteLength > 0;
            pictureFile.path = "";
            return there ? image : "";
        }
        return appIcon === null || name === appIcon ? "" : Icons.apps.icon(name);
    }

    // The program that sent it, when it says which process it is and still runs
    function program(hints: var): string {
        const pid = Number(hints?.["sender-pid"] ?? 0);
        if (!(pid > 1))
            return "";
        processName.path = `/proc/${Math.floor(pid)}/comm`;
        const name = processName.text().trim();
        processName.path = "";
        return name;
    }

    // What was closed, from the words of KDE, earlyoom and systemd-oomd. "" when they do not say
    function closedProgram(body: string): string {
        const found = /<(?:command|tt|code|b)>([^<]+)</.exec(body) ?? /process \d+:? "?([^"\n,]+)/i.exec(body) ?? /^(?:The background service )?(\S+) has been terminated/.exec(body.replace(/<[^>]*>/g, ""));
        const id = (found?.[1] ?? "").trim().replace(/\\x2d/g, "-").replace(/^app-(?:[a-z]+-)?(.+?)(?:[@-][0-9a-f]+)?\.(?:scope|service|slice)$/i, "$1").replace(/\.(?:scope|service|slice)$/, "");
        return id ? ProgramFiles.heuristicLookup(id)?.name || id : "";
    }

    function isNamelessRun(closed: string): bool {
        return /^run-[pru][0-9a-f]+(-i\d+)?$/.test(closed);
    }

    // The same again within these minutes counts up. { key: { id, at, times, closed } }
    readonly property int sameFor: 10
    property var lately: ({})

    function sameKey(kind: string, notice: var): string {
        return kind === "memory" ? kind : JSON.stringify([notice.appName, notice.summary, notice.body]);
    }

    // Quiet ones: who plays a sound of their own, and what is no news
    function sounds(notif: var): bool {
        return !notif.hints["suppress-sound"] && root.isNews(notif);
    }

    // Not the unimportant, progress and what replaces itself
    function isNews(notif: var): bool {
        const hints = notif.hints;
        return notif.urgency !== NotificationUrgency.Low && hints["value"] === undefined && hints["x-canonical-private-synchronous"] === undefined;
    }

    function receive(notif: var): void {
        const isTransient = Boolean(notif["transient"] || notif.isTransient);
        const syncTag = notif.hints?.["x-canonical-private-synchronous"];
        if (syncTag !== undefined && syncTag !== "") {
            for (const prev of [...store.notifs]) {
                if (prev.hints?.["x-canonical-private-synchronous"] === syncTag)
                    prev.dismiss();
            }
        }
        const said = root.known(notif.appName, notif.appIcon, notif.summary, notif.body, notif.hints);
        if (said.kind === "memory" && root.isNamelessRun(root.closedProgram(notif.body)))
            return;
        const sender = root.senderOf(notif, said);
        const choice = NoticeSenders.choiceFor(sender);
        const chosen = root.chosenToDisturb(choice, notif.hints);
        if (choice.on && choice.sound && root.sounds(notif))
            chosen ? Sounds.happenedThroughQuiet("notice") : Sounds.happened("notice");
        if (choice.on && root.isNews(notif) && root.mayDisturb(notif, chosen))
            NoticeFlash.came();
        const remember = kept => {
            if (sender && kept)
                NoticeSenders.heard(sender, kept.id, [...store.notifs].map(n => n.id));
        };
        if (isTransient) {
            if (said.kind !== "memory" && said.name === notif.appName && said.icon === notif.appIcon) {
                remember(root.keep(notif, choice.on && root.shouldShowPopup(notif, chosen), chosen));
                return;
            }
        }
        const clean = cleaned.createObject(root, { notif });
        const now = Date.now(), next = {};
        for (const key in root.lately) {
            if (now - root.lately[key].at < root.sameFor * 60000)
                next[key] = root.lately[key];
        }
        // Progress and messages that replace each other look after themselves
        const counts = !isTransient && clean.hints["value"] === undefined && clean.hints["x-canonical-private-synchronous"] === undefined;
        const key = root.sameKey(clean.kind, clean);
        const before = counts ? next[key] : undefined;
        const old = before ? [...store.notifs].find(n => n.id === before.id) : null;
        if (old) {
            clean.times = before.times + 1;
            clean.others = before.closed;
            clean.take();
        }
        const shown = choice.on && root.shouldShowPopup(clean, chosen);
        const kept = root.keep(clean, shown, chosen);
        const heldBack = !shown && root.quiet;
        const goneTooSoon = shown && kept.stands && !root.reachesFreeScreen;
        if (choice.on && (heldBack || goneTooSoon) && !root.listOpen && !isTransient)
            root.missed = [...root.stillThere(root.missed), { id: kept.id, reason: PersistentState.doNotDisturb ? "" : root.holding[0] ?? "" }];
        remember(kept);
        old?.dismiss();
        if (counts)
            next[key] = { id: kept.id, at: now, times: clean.times, closed: [...clean.closedNow, ...clean.others] };
        root.lately = next;
    }

    // Eight times the same from before this was so: the newest stays
    Component.onCompleted: {
        const seen = new Set();
        for (const n of [...store.notifs]) {
            const key = root.sameKey(root.known(n.appName, n.appIcon, n.summary, n.body, null).kind, n);
            if (seen.has(key))
                n.dismiss();
            seen.add(key);
        }
    }

    FileView {
        id: processName

        blockLoading: true
        blockAllReads: true
        printErrors: false
    }

    FileView {
        id: pictureFile

        blockLoading: true
        blockAllReads: true
        printErrors: false
    }

    readonly property Shortage shortage: Shortage {}

    QtObject {
        id: openTasks

        readonly property string identifier: "muda-task-manager"
        readonly property string text: Tr.tr("Open Task Manager")

        function invoke(): void {
            Quickshell.execDetached([`${Paths.modules}/task-manager/open`]);
        }
    }

    // What the store gets instead of the message itself: the same properties, in plain words.
    // Copied, not bound: the message is gone before the store lets go of it
    Component {
        id: cleaned

        QtObject {
            id: clean

            property var notif: null
            property string kind: ""
            property int times: 1
            // Memory only: what was closed, now and by the ones before
            property var closedNow: []
            property var others: []

            property bool tracked: false
            property string summary: ""
            property string body: ""
            property string appName: ""
            property string appIcon: ""
            property string image: ""
            property var hints: ({})
            property real expireTimeout: 0
            property int urgency: 1
            property bool resident: false
            property bool hasActionIcons: false
            property list<var> actions: []

            signal closed

            function dismiss(): void {
                clean.notif?.dismiss();
            }

            function take(): void {
                const n = clean.notif;
                if (!n)
                    return;
                const said = root.known(n.appName, n.appIcon, n.summary, n.body, n.hints);
                clean.kind = said.kind;
                clean.hints = n.hints;
                clean.image = root.picture(n.image, said.kind !== "" ? null : n.appIcon);
                clean.expireTimeout = n.expireTimeout;
                clean.urgency = n.urgency;
                clean.resident = n.resident;
                clean.hasActionIcons = n.hasActionIcons;
                clean.appName = said.name;
                clean.appIcon = said.icon;
                let title = n.summary;
                if (said.kind === "memory") {
                    const closed = root.closedProgram(n.body);
                    clean.closedNow = closed ? [closed] : [];
                    const all = [...new Set([...clean.closedNow, ...clean.others])];
                    title = clean.times > 1 ? Tr.tr("%1 programs were closed").arg(clean.times) : closed ? Tr.tr("%1 was closed").arg(closed) : Tr.tr("A program was closed");
                    clean.body = (clean.times > 1 && all.length > 0 ? `${all.join(", ").replace(/&/g, "&amp;").replace(/</g, "&lt;")}. ` : "") + Tr.tr("The memory of the computer was full, and without this everything would have stopped. Close programs or browser tabs that you do not need.");
                    clean.actions = [...n.actions, openTasks];
                } else {
                    clean.body = n.body;
                    clean.actions = [...n.actions];
                }
                clean.summary = clean.times > 1 && said.kind !== "memory" ? `${title} (${clean.times})` : title;
            }

            readonly property var said: {
                const n = clean.notif;
                return n ? [n.summary, n.body, n.appName, n.appIcon, n.image, n.hints, n.expireTimeout, n.urgency, n.actions] : null;
            }

            onSaidChanged: clean.take()
            Component.onCompleted: clean.take()
            onTrackedChanged: {
                if (clean.notif)
                    clean.notif.tracked = clean.tracked;
            }

            readonly property Connections watch: Connections {
                target: clean.notif

                function onClosed(): void {
                    clean.notif = null;
                    clean.closed();
                    clean.destroy();
                }
            }
        }
    }

    Connections {
        function onDoNotDisturbChanged(): void {
            if (!GlobalConfig.utilities.toasts.dndChanged)
                return;

            if (PersistentState.doNotDisturb)
                Toaster.toast(Tr.tr("Do not disturb enabled"), Tr.tr("Popup notifications are now disabled"), "do_not_disturb_on");
            else
                Toaster.toast(Tr.tr("Do not disturb disabled"), Tr.tr("Popup notifications are now enabled"), "do_not_disturb_off");
        }

        target: PersistentState
    }

    NotifStore {
        id: store
    }

    NotificationServer {
        id: server

        keepOnReload: false
        actionsSupported: true
        bodyHyperlinksSupported: true
        bodyImagesSupported: true
        bodyMarkupSupported: true
        imageSupported: true
        persistenceSupported: true

        onNotification: notif => root.receive(notif)
    }

    InternalIpc.Handler {
        function clear(): void {
            root.clear();
        }

        function isDndEnabled(): bool {
            return root.quiet;
        }

        function toggleDnd(): void {
            root.setQuiet(!root.quiet);
        }

        function enableDnd(): void {
            root.setQuiet(true);
        }

        function disableDnd(): void {
            root.setQuiet(false);
        }

        target: "notifs"
    }
}
