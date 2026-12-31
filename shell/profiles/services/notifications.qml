pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Caelestia
import Caelestia.I18n
import Caelestia.Models
import Caelestia.Services
import Caelestia.State
import qs.services
import qs.utils
import "words.js" as Words

Scope {
    id: root

    property bool active: false
    // What goes on now, from the other services
    property bool recording: false
    property bool sharing: false
    property bool playing: false
    readonly property alias quietWhile: quietFile.values

    function setQuietWhile(reason: string, on: bool): void {
        quietFile.change({ [reason]: on });
    }

    Binding {
        target: Notifs
        property: "quietReasons"
        value: [
            root.recording && root.quietWhile.record ? "record" : "",
            root.sharing && root.quietWhile.share ? "share" : "",
            root.playing ? "game" : ""
        ].filter(Boolean)
    }

    Kept {
        id: quietFile

        name: "quiet-while"
        folder: Paths.state
        standards: ({ record: true, share: true })
    }

    // A message of Muda to the user; how: as in Notices.qml
    function tell(title: string, text: string, icon: string, how = {}): void {
        messages.tell(title, text, icon, how);
    }

    Notices {
        id: messages

        app: "Muda"
    }

    readonly property bool toastsAreDrawn: !root.active
    readonly property var unseenFailures: root.toastsAreDrawn ? [] : [...Toaster.toasts].filter(t => t.type === Toast.Warning || t.type === Toast.Error)

    Variants {
        model: root.unseenFailures

        QtObject {
            required property Toast modelData

            Component.onCompleted: {
                const failed = modelData.type === Toast.Error;
                root.tell(Tr.trMarked(modelData.title), Tr.trMarked(modelData.message), failed ? "dialog-error" : "dialog-warning", { options: failed ? ["-u", "critical"] : [] });
            }
        }
    }

    NotifPopups {
        id: notifPopups

        store: root.active ? Notifs.store : null
        fullscreen: root.active && Notifs.hasFullscreen()
    }

    readonly property int count: root.active ? Notifs.list.length : 0
    readonly property bool dnd: root.active && Notifs.quiet
    // Not even an urgent one or a call is shown
    readonly property bool muted: root.active && PersistentState.doNotDisturb
    // The newest first: { id, summary, body, words, rich, appName, appIcon, image, urgency, timeStr, actions, buttons, opens }
    property var list: []
    property var arrived: []
    readonly property var popups: root.muted || SessionManager.locked ? [] : root.arrived
    // [{ appName, appIcon, notifications }]
    readonly property var groups: {
        const all = new Map();
        for (const n of root.list) {
            const group = all.get(n.appName) ?? { appName: n.appName, appIcon: "", notifications: [] };
            group.appIcon = group.appIcon || n.appIcon;
            group.notifications.push(n);
            all.set(n.appName, group);
        }
        return [...all.values()];
    }
    readonly property var countByApp: root.groups.reduce((all, g) => {
        const name = g.appName.toLowerCase();
        all[name] = (all[name] ?? 0) + g.notifications.length;
        return all;
    }, {})

    // Of a program under each of its names, in small letters
    function countFor(names: var): int {
        return names.reduce((sum, name) => sum + (root.countByApp[name] ?? 0), 0);
    }

    function entry(n: var): var {
        const body = n.body.slice(0, 4000);
        const actions = [...n.actions].map(a => ({ identifier: String(a.identifier), text: String(a.text) }));
        return {
            id: String(n.id),
            summary: n.summary,
            body: n.body,
            words: Words.plain(body),
            rich: Words.rich(body, n.appName),
            appName: n.appName,
            appIcon: n.appIcon,
            image: n.image,
            urgency: Number(n.urgency),
            timeStr: Tr.trMarked(n.timeStr),
            actions,
            buttons: actions.filter(a => a.identifier !== "default"),
            opens: actions.some(a => a.identifier === "default")
        };
    }

    function refresh(): void {
        const before = new Map(root.list.map(n => [n.id, n]));
        const list = !root.active ? [] : [...Notifs.list].map(n => {
            const now = root.entry(n), old = before.get(now.id);
            return old && JSON.stringify(old) === JSON.stringify(now) ? old : now;
        });
        const shown = new Set();
        for (const g of notifPopups.groups) {
            for (const n of g.notifs)
                shown.add(String(n.id));
        }
        const arrived = list.filter(n => shown.has(n.id));
        const differs = (a, b) => a.length !== b.length || a.some((n, i) => n !== b[i]);
        if (differs(root.list, list))
            root.list = list;
        if (differs(root.arrived, arrived))
            root.arrived = arrived;
    }

    onActiveChanged: Qt.callLater(root.refresh)
    Component.onCompleted: root.refresh()

    Connections {
        target: root.active ? Notifs.store : null

        function onNotifsChanged(): void {
            Qt.callLater(root.refresh);
        }

        function onNotifEdited(): void {
            Qt.callLater(root.refresh);
        }
    }

    Connections {
        target: root.active ? notifPopups : null

        function onGroupsChanged(): void {
            Qt.callLater(root.refresh);
        }
    }

    function findNotif(id: string): var {
        return [...Notifs.list].find(n => String(n.id) === id) ?? null;
    }

    function dismiss(id: string): void {
        root.findNotif(id)?.dismiss();
    }

    function dismissPopup(id: string): void {
        const n = root.findNotif(id);
        if (n)
            notifPopups.dismiss(n);
    }

    function invokeAction(id: string, actionId: string): void {
        const action = [...(root.findNotif(id)?.actions ?? [])].find(a => String(a.identifier) === actionId);
        if (action)
            action.invoke();
    }

    function openLink(link: string): bool {
        const url = String(link ?? "").trim();
        return /^(?:https?|mailto):/i.test(url) && Qt.openUrlExternally(url);
    }

    function clearAll() {
        Notifs.store.clear();
    }

    function toggleDnd() {
        Notifs.setQuiet(!Notifs.quiet);
    }

    // Focus session: do not disturb until focusUntil (ms since 1970, 0 is none), then as it was before
    readonly property var focus: focusFile.stored?.until ? focusFile.stored : null
    property real focusLeft: 0
    property int focusMinutes: 25
    readonly property real focusUntil: Number(root.focus?.until) || 0
    readonly property bool onBreak: root.focus?.pause === true
    readonly property string focusText: {
        if (root.focusLeft <= 0)
            return "";
        if (root.focusLeft <= 60000)
            return `${Math.ceil(root.focusLeft / 1000)}s`;
        const m = Math.ceil(root.focusLeft / 60000);
        return m < 60 ? `${m}m` : `${Math.floor(m / 60)}:${String(m % 60).padStart(2, "0")}`;
    }

    function startFocus(minutes) {
        root.focusMinutes = Math.max(1, Number(minutes) || 0);
        root.saveFocus({ until: Date.now() + root.focusMinutes * 60000, minutes: root.focusMinutes, dnd: root.focus?.dnd ?? PersistentState.doNotDisturb });
        PersistentState.doNotDisturb = true;
    }

    function startBreak(minutes) {
        root.endFocus();
        root.saveFocus({ until: Date.now() + Math.max(1, Number(minutes) || 0) * 60000, minutes: root.focusMinutes, pause: true });
    }

    function endFocus() {
        if (!root.focus)
            return;
        if (root.focus.dnd !== undefined)
            PersistentState.doNotDisturb = Boolean(root.focus.dnd);
        root.saveFocus(null);
    }

    function saveFocus(next) {
        focusFile.put(next);
    }

    function countFocus(): void {
        focusTimer.stop();
        // focusUntil and onBreak are not new yet when this runs from onFocusChanged
        const left = root.focus ? (Number(root.focus.until) || 0) - Date.now() : 0;
        root.focusLeft = Math.max(0, left);
        if (left > 0) {
            focusTimer.interval = left % (left > 60000 ? 60000 : 1000) + 20;
            focusTimer.start();
        } else if (root.focus) {
            const pause = root.focus.pause === true;
            root.endFocus();
            if (left > -90000)
                root.tellFocusEnd(pause);
        }
    }

    function tellFocusEnd(pause: bool): void {
        root.tell(pause ? Tr.tr("The break is over") : Tr.tr("Focus session complete"), pause ? "" : Tr.tr("Time for a break"), "clock", {
            options: ["-a", Tr.tr("Focus")],
            buttons: [["again", pause ? Tr.tr("Focus") : Tr.tr("Again")], ...(pause ? [] : [["pause", Tr.tr("Break of 5")]])],
            pressed: key => key === "again" ? root.startFocus(root.focusMinutes) : root.startBreak(5)
        });
    }

    onFocusChanged: root.countFocus()

    Timer {
        id: focusTimer

        onTriggered: root.countFocus()
    }

    // A restart of the shell must not leave do not disturb on
    Kept {
        id: focusFile

        name: "focus-session"
        folder: Paths.state
        onRead: root.focusMinutes = Number(focusFile.stored?.minutes) || 25
    }
}
