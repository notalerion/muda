pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia.I18n
import Caelestia.Models
import Caelestia.State
import qs.services
import qs.utils

Scope {
    id: root

    property bool active: false

    NotifPopups {
        id: notifPopups

        store: root.active ? Notifs.store : null
        fullscreen: root.active && Notifs.hasFullscreen()
    }

    function serializeNotif(n) {
        return {
            id: String(n.id ?? ""),
            summary: String(n.summary ?? ""),
            body: String(n.body ?? ""),
            appName: String(n.appName ?? ""),
            appIcon: String(n.appIcon ?? ""),
            image: String(n.image ?? ""),
            urgency: Number(n.urgency ?? 1),
            timeStr: Tr.trMarked(String(n.timeStr ?? "")), // comes with its note for translators
            actions: n.actions ? [...n.actions].map(a => ({
                identifier: String(a.identifier ?? ""),
                text: String(a.text ?? "")
            })) : []
        };
    }

    readonly property int count: root.active ? Notifs.list.length : 0
    readonly property bool dnd: root.active ? PersistentState.doNotDisturb : false
    readonly property var list: root.active ? [...Notifs.list].map(n => serializeNotif(n)) : []
    readonly property var countByApp: {
        if (!root.active)
            return ({});
        const counts = ({});
        for (const n of Notifs.list) {
            const k = String(n.appName ?? "").toLowerCase();
            if (k !== "")
                counts[k] = (counts[k] || 0) + 1;
        }
        return counts;
    }
    readonly property var popups: {
        if (!root.active)
            return [];
        const out = [];
        for (const g of notifPopups.groups) {
            for (const n of g.notifs)
                out.push(serializeNotif(n));
        }
        return out;
    }

    function findNotif(id) {
        const key = String(id ?? "");
        for (const n of Notifs.list) {
            if (String(n.id) === key)
                return n;
        }
        return null;
    }

    function dismiss(id) {
        const n = findNotif(id);
        if (n)
            n.dismiss();
    }

    function dismissPopup(id) {
        const n = findNotif(id);
        if (n)
            notifPopups.dismiss(n);
    }

    function invokeAction(id, actionId) {
        const n = findNotif(id);
        if (!n)
            return;
        if (actionId === "default") {
            n.invokeDefaultAction();
            return;
        }
        for (const a of n.actions) {
            if (String(a.identifier) === String(actionId)) {
                a.invoke();
                return;
            }
        }
    }

    function clearAll() {
        Notifs.store.clear();
    }

    function toggleDnd() {
        PersistentState.doNotDisturb = !PersistentState.doNotDisturb;
    }

    // Focus session: do not disturb until focusUntil (ms since 1970, 0 is none), then as it was before
    property var focus: null
    readonly property real focusUntil: Number(root.focus?.until) || 0

    function startFocus(minutes) {
        const until = Date.now() + Math.max(1, Number(minutes) || 0) * 60000;
        root.saveFocus({ until: until, dnd: root.focus?.dnd ?? PersistentState.doNotDisturb });
        PersistentState.doNotDisturb = true;
    }

    function endFocus() {
        if (!root.focus)
            return;
        PersistentState.doNotDisturb = Boolean(root.focus.dnd);
        root.saveFocus(null);
    }

    function saveFocus(next) {
        root.focus = next;
        focusFile.setText(JSON.stringify(next));
    }

    onFocusUntilChanged: {
        if (root.focus !== null) {
            focusTimer.interval = Math.max(1, Math.min(3600000, Math.round(root.focusUntil - Date.now())));
            focusTimer.restart();
        }
    }

    Timer {
        id: focusTimer

        running: root.focus !== null
        interval: Math.max(1, Math.min(3600000, Math.round(root.focusUntil - Date.now())))
        repeat: false
        onTriggered: {
            if (Date.now() < root.focusUntil) {
                focusTimer.interval = Math.max(1, Math.min(3600000, Math.round(root.focusUntil - Date.now())));
                focusTimer.restart();
                return;
            }
            root.endFocus();
            Quickshell.execDetached(["notify-send", "-a", Tr.tr("Focus"), "-i", "clock", Tr.tr("Focus session complete"), Tr.tr("Time for a break")]);
        }
    }

    // A restart of the shell must not leave do not disturb on
    FileView {
        id: focusFile

        path: `${Paths.state}/focus-session.json`
        printErrors: false
        onLoaded: {
            try {
                root.focus = JSON.parse(text());
            } catch (e) {
                root.focus = null;
            }
        }
    }
}
