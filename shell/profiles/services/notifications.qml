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

    property var _serializedCache: ({})

    function serializeNotif(n) {
        const id = String(n.id ?? "");
        const summary = String(n.summary ?? "");
        const body = String(n.body ?? "");
        const appName = String(n.appName ?? "");
        const appIcon = String(n.appIcon ?? "");
        const image = String(n.image ?? "");
        const urgency = Number(n.urgency ?? 1);
        const timeStr = Tr.trMarked(String(n.timeStr ?? "")); // comes with its note for translators
        const rawActions = n.actions;
        const actLen = rawActions ? rawActions.length : 0;

        const prev = id !== "" ? root._serializedCache[id] : null;
        if (prev && prev.summary === summary && prev.body === body && prev.appName === appName
            && prev.appIcon === appIcon && prev.image === image && prev.urgency === urgency
            && prev.timeStr === timeStr && prev.actions.length === actLen) {
            let sameActs = true;
            for (let i = 0; i < actLen; i++) {
                const a = rawActions[i];
                if (prev.actions[i].identifier !== String(a.identifier ?? "") || prev.actions[i].text !== String(a.text ?? "")) {
                    sameActs = false;
                    break;
                }
            }
            if (sameActs)
                return prev;
        }

        const actions = new Array(actLen);
        for (let i = 0; i < actLen; i++) {
            const a = rawActions[i];
            actions[i] = {
                identifier: String(a.identifier ?? ""),
                text: String(a.text ?? "")
            };
        }
        const entry = { id, summary, body, appName, appIcon, image, urgency, timeStr, actions };
        if (id !== "")
            root._serializedCache[id] = entry;
        return entry;
    }

    readonly property int count: root.active ? Notifs.list.length : 0
    readonly property bool dnd: root.active ? PersistentState.doNotDisturb : false
    property var list: []
    property var countByApp: ({})
    property var popups: []
    property bool _listQueued: false
    property bool _popupsQueued: false

    function _sameObj(a, b): bool {
        const ka = Object.keys(a), kb = Object.keys(b);
        if (ka.length !== kb.length)
            return false;
        for (let i = 0; i < ka.length; i++) {
            const k = ka[i];
            if (a[k] !== b[k])
                return false;
        }
        return true;
    }

    function _scheduleList(): void {
        if (!root.active || root._listQueued)
            return;
        root._listQueued = true;
        Qt.callLater(root._rebuildList);
    }

    function _schedulePopups(): void {
        if (!root.active || root._popupsQueued)
            return;
        root._popupsQueued = true;
        Qt.callLater(root._rebuildPopups);
    }

    function _rebuildList(): void {
        root._listQueued = false;
        if (!root.active) {
            root._serializedCache = ({});
            if (root.list.length > 0)
                root.list = [];
            if (Object.keys(root.countByApp).length > 0)
                root.countByApp = ({});
            return;
        }
        const src = Notifs.list;
        const nextList = new Array(src.length);
        const counts = ({});
        const nextCache = ({});
        for (let i = 0; i < src.length; i++) {
            const n = src[i];
            const item = serializeNotif(n);
            nextList[i] = item;
            if (item.id !== "")
                nextCache[item.id] = item;
            const k = item.appName.toLowerCase();
            if (k !== "")
                counts[k] = (counts[k] || 0) + 1;
        }
        root._serializedCache = nextCache;

        if (root.list.length !== nextList.length || !root.list.every((v, i) => v === nextList[i]))
            root.list = nextList;
        if (!root._sameObj(root.countByApp, counts))
            root.countByApp = counts;
        root._rebuildPopups();
    }

    function _rebuildPopups(): void {
        root._popupsQueued = false;
        if (!root.active) {
            if (root.popups.length > 0)
                root.popups = [];
            return;
        }
        const out = [];
        for (const g of notifPopups.groups) {
            for (const n of g.notifs)
                out.push(serializeNotif(n));
        }
        if (root.popups.length !== out.length || !root.popups.every((v, i) => v === out[i]))
            root.popups = out;
    }

    onActiveChanged: {
        root._rebuildList();
        root._rebuildPopups();
    }
    Component.onCompleted: {
        root._rebuildList();
        root._rebuildPopups();
    }

    Connections {
        target: root.active ? Notifs.store : null

        function onNotifsChanged(): void {
            root._scheduleList();
        }
    }

    Connections {
        target: root.active ? notifPopups : null

        function onGroupsChanged(): void {
            root._schedulePopups();
        }
    }

    Instantiator {
        model: root.active ? Notifs.list : []
        delegate: QtObject {
            id: notifDel

            required property var modelData

            readonly property Connections notifConn: Connections {
                target: notifDel.modelData

                function onChanged(): void {
                    root._scheduleList();
                }
                function onTimeStrChanged(): void {
                    root._scheduleList();
                }
            }
        }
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
