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
import Caelestia.State
import qs.components.misc
import qs.services
import qs.utils

Singleton {
    id: root

    readonly property alias store: store
    readonly property alias list: store.notifs
    readonly property alias groups: store.groups

    function hasFullscreen(): bool {
        for (const monitor of Hypr.monitors.values) {
            if (monitor?.activeWorkspace?.toplevels.values.some(t => Hypr.ipc(t)?.fullscreen > 1))
                return true;
        }
        return false;
    }

    property var quietReasons: []
    property bool quietLifted: false
    property string lastReason: ""
    property int missed: 0
    readonly property bool held: root.quietReasons.length > 0 && !root.quietLifted
    readonly property bool quiet: PersistentState.doNotDisturb || root.held

    function setQuiet(on: bool): void {
        const byItself = root.quietReasons.length > 0;
        root.quietLifted = !on && byItself;
        PersistentState.doNotDisturb = on && (!byItself || PersistentState.doNotDisturb);
    }

    function comesThrough(urgency: int, hints: var): bool {
        return urgency === NotificationUrgency.Critical || String(hints?.["category"] ?? "").startsWith("call");
    }

    function shouldShowPopup(notice: var): bool {
        if (PersistentState.doNotDisturb || ShellState.anySidebarOpen())
            return false;
        return !root.held || root.comesThrough(notice.urgency, notice.hints);
    }

    onQuietReasonsChanged: {
        if (root.quietReasons.length > 0) {
            root.lastReason = root.quietReasons[0];
            quietOver.stop();
        } else if (root.lastReason !== "") {
            quietOver.restart();
        }
    }

    readonly property int pauseBetweenShares: 3000

    Timer {
        id: quietOver

        interval: root.pauseBetweenShares
        onTriggered: {
            const count = root.missed, reason = root.lastReason;
            root.missed = 0;
            root.lastReason = "";
            root.quietLifted = false;
            if (count > 0 && !PersistentState.doNotDisturb)
                root.tellMissed(count, reason);
        }
    }

    function tellMissed(count: int, reason: string): void {
        const words = ({
                record: count === 1 ? Tr.tr("1 notice while you were recording") : Tr.tr("%1 notices while you were recording").arg(count),
                share: count === 1 ? Tr.tr("1 notice while you were sharing") : Tr.tr("%1 notices while you were sharing").arg(count),
                game: count === 1 ? Tr.tr("1 notice while you were playing") : Tr.tr("%1 notices while you were playing").arg(count)
            })[reason];
        missedNotice.exec(["notify-send", "-a", Tr.tr("Notifications"), "-i", "preferences-desktop-notification", "-e", "-A", `default=${Tr.tr("Open")}`, "--", words]);
    }

    Process {
        id: missedNotice

        stdout: StdioCollector {
            onStreamFinished: {
                if (text.trim() === "default")
                    ShellState.forActive().sidebar = true;
            }
        }
    }

    // --- Every notice gets a name people know and an icon that exists, here for all styles ---

    // Parts of the system. from: how they call themselves, words: what their text is about, in the languages we have
    readonly property var kinds: [
        { id: "memory", name: Tr.tr("Memory"), icons: ["memory", "device-memory", "utilities-system-monitor"], from: /^(oom[-_]?notifier|linux kernel|earlyoom|systemd-oomd|nohang)$/, words: /low memory|out of memory|memory shortage|poca memoria|falta de memoria|escasez de memoria|pouca mem[oó]ria|falta de mem[oó]ria/ },
        { id: "bluetooth", name: Tr.tr("Bluetooth"), icons: ["preferences-system-bluetooth", "bluetooth"], from: /^(bluedevil|blueman.*|blueberry.*)$/, words: /bluetooth/ },
        { id: "usb", name: Tr.tr("USB"), icons: ["drive-removable-media-usb", "drive-removable-media"], from: /^(devicenotifications?|udiskie)$/, words: /\busb\b/ },
        { id: "storage", name: Tr.tr("Storage"), icons: ["drive-harddisk"], from: /^(freespacenotifier|org\.kde\.kded\.smart|smartd|smart-notifier)$/, words: /disk space|\bdis[ck]o? (is )?(full|lleno|cheio)|espacio en disco|espaço em disco/ },
        { id: "updates", name: Tr.tr("Updates"), icons: ["system-software-update"], from: /^(packagekit.*|fwupd.*|arch-update|updates?)$/, words: /\bupdates?\b|actualizaci|atualiza/ },
        { id: "battery", name: Tr.tr("Battery"), icons: ["battery-low", "battery", "preferences-system-power-management"], from: /^(powerdevil|poweralertd?|batsignal|cbatticon|upower|power)$/, words: /\bbattery|bater[ií]a/ },
        { id: "network", name: Tr.tr("Network"), icons: ["network-wireless", "preferences-system-network", "network-wired"], from: /^(networkmanagement|networkmanager.*|nm-applet|network)$/, words: /\bnetwork|wi-?fi|\bvpn\b|internet|conexi[oó]n de red|\brede\b/ },
        { id: "security", name: Tr.tr("Security"), icons: ["security-high", "preferences-security-firewall"], from: /^(polkit-.*|ksecretd|kwalletd?\d?|firewalld?|security)$/, words: /firewall|password|contraseña|palavra-passe/ },
        { id: "printer", name: Tr.tr("Printer"), icons: ["printer"], from: /^(printmanager|cups.*|system-config-printer.*)$/, words: /\bprinter|impresora|impressora/ },
        { id: "script", name: Tr.tr("Script"), icons: ["utilities-terminal", "text-x-script"], from: /^(notify-send|bash|sh|zsh|fish|python[\d.]*|perl)?$/, words: null },
        { id: "system", name: Tr.tr("System"), icons: ["preferences-system", "applications-system"], from: /^(plasma_workspace|kwin.*|libnotificationmanager|kaccess|ksmserver|xdg-desktop-portal.*|systembus-notify|system notifications|systemd.*|kded\d?)$/, words: null }
    ]

    // A name that exists, "" when there is none
    function firstIcon(names: var): string {
        return names.find(n => Icons.apps.icon(n) !== "") ?? "";
    }

    // { kind, name, icon } for what the sender says; hints: only for a new one
    function known(appName: string, appIcon: string, summary: string, body: string, hints: var): var {
        const component = String(hints?.["x-kde-appname"] ?? ""), entryId = String(hints?.["desktop-entry"] ?? "");
        const from = [component, entryId.replace(/^org\.kde\./, ""), entryId, appName].map(n => n.trim().toLowerCase());
        const told = from.filter(n => n !== "");
        let kind = told.length === 0 ? root.kinds.find(k => k.id === "script") : root.kinds.find(k => told.some(n => k.from.test(n)));
        // Who only passes messages on says little: the text knows more
        if (kind && !kind.words) {
            const text = `${summary}\n${body}`.toLowerCase();
            kind = root.kinds.find(k => k.words?.test(text)) ?? kind;
        }
        if (kind)
            return { kind: kind.id, name: kind.name, icon: root.firstIcon(kind.id === "script" && appIcon ? [appIcon, ...kind.icons] : kind.icons) };
        if (/^(muda|caelestia(-shell)?|quickshell)$/i.test(appName))
            return { kind: "", name: "Muda", icon: root.firstIcon([appIcon, "preferences-system"].filter(n => n)) };

        const entry = entryId ? DesktopEntries.byId(entryId) ?? DesktopEntries.heuristicLookup(entryId) : null;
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
        return id ? DesktopEntries.heuristicLookup(id)?.name || id : "";
    }

    // The same again within these minutes counts up. { key: { id, at, times, closed } }
    readonly property int sameFor: 10
    property var lately: ({})

    // Quiet ones: who plays a sound of their own, the unimportant, progress and what replaces itself
    function sounds(notif: Notification): bool {
        const hints = notif.hints;
        return !hints["suppress-sound"] && notif.urgency !== NotificationUrgency.Low && hints["value"] === undefined && hints["x-canonical-private-synchronous"] === undefined;
    }

    function receive(notif: Notification): void {
        if (root.sounds(notif))
            Sounds.happened("notice");
        // The store asks the message itself whether it may outlive the session ("transient", a word QML keeps for itself):
        // one that is right already goes there as it is
        if (notif["transient"]) {
            const said = root.known(notif.appName, notif.appIcon, notif.summary, notif.body, notif.hints);
            if (said.kind !== "memory" && said.name === notif.appName && said.icon === notif.appIcon) {
                store.add(notif, root.shouldShowPopup(notif));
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
        const counts = !notif["transient"] && clean.hints["value"] === undefined && clean.hints["x-canonical-private-synchronous"] === undefined;
        const key = clean.kind === "memory" ? "memory" : JSON.stringify([clean.appName, clean.summary, clean.body]);
        const before = counts ? next[key] : undefined;
        const old = before ? [...store.notifs].find(n => n.id === before.id) : null;
        if (old) {
            clean.times = before.times + 1;
            clean.others = before.closed;
            clean.take();
        }
        const shown = root.shouldShowPopup(clean);
        if (!shown && root.held && !ShellState.anySidebarOpen())
            root.missed++;
        const kept = store.add(clean, shown);
        old?.dismiss();
        if (counts)
            next[key] = { id: kept.id, at: now, times: clean.times, closed: [...clean.closedNow, ...clean.others] };
        root.lately = next;
    }

    // Eight times the same from before this was so: the newest stays
    Component.onCompleted: {
        const seen = [];
        for (const n of [...store.notifs]) {
            const key = root.known(n.appName, n.appIcon, n.summary, n.body, null).kind === "memory" ? "memory" : JSON.stringify([n.appName, n.summary, n.body]);
            if (seen.includes(key))
                n.dismiss();
            else
                seen.push(key);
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
            Quickshell.execDetached([`${String(Quickshell.env("MUDA_MODULES_ROOT") || "") || Quickshell.shellPath("../modules")}/task-manager/open`]);
        }
    }

    // What the store gets instead of the message itself: the same properties, in plain words.
    // Copied, not bound: the message is gone before the store lets go of it
    Component {
        id: cleaned

        QtObject {
            id: clean

            property Notification notif: null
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
                function onSummaryChanged(): void {
                    clean.take();
                }
                function onBodyChanged(): void {
                    clean.take();
                }
                function onAppNameChanged(): void {
                    clean.take();
                }
                function onAppIconChanged(): void {
                    clean.take();
                }
                function onImageChanged(): void {
                    clean.take();
                }
                function onHintsChanged(): void {
                    clean.take();
                }
                function onExpireTimeoutChanged(): void {
                    clean.take();
                }
                function onUrgencyChanged(): void {
                    clean.take();
                }
                function onActionsChanged(): void {
                    clean.take();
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
        extraHints: ["x-caelestia-actions"]

        onNotification: notif => root.receive(notif)
    }

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "clearNotifs"
        description: "Clear all notifications"
        onPressed: store.clear()
    }

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "toggleDnd"
        description: "Toggle do not disturb"
        onPressed: root.setQuiet(!root.quiet)
    }

    InternalIpc.Handler {
        function clear(): void {
            store.clear();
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
