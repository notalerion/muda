pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia
import Caelestia.I18n
import Caelestia.Models
import Caelestia.State
import qs.services
import qs.utils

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
    readonly property bool dnd: root.active && Notifs.quiet
    // Not even an urgent one or a call is shown
    readonly property bool muted: root.active && PersistentState.doNotDisturb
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
        const shown = new Set();
        for (const g of notifPopups.groups) {
            for (const n of g.notifs)
                shown.add(String(n.id));
        }
        const out = [...Notifs.list].filter(n => shown.has(String(n.id))).map(n => serializeNotif(n));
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

        function onNotifEdited(): void {
            root._scheduleList();
        }
    }

    Connections {
        target: root.active ? notifPopups : null

        function onGroupsChanged(): void {
            root._schedulePopups();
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
        const buttons = ["-A", `again=${pause ? Tr.tr("Focus") : Tr.tr("Again")}`, ...(pause ? [] : ["-A", `pause=${Tr.tr("Break of 5")}`])];
        const words = pause ? [Tr.tr("The break is over")] : [Tr.tr("Focus session complete"), Tr.tr("Time for a break")];
        focusNotice.exec(["notify-send", "-a", Tr.tr("Focus"), "-i", "clock", ...buttons, "--", ...words]);
    }

    onFocusChanged: root.countFocus()

    Timer {
        id: focusTimer

        onTriggered: root.countFocus()
    }

    Process {
        id: focusNotice

        stdout: StdioCollector {
            onStreamFinished: {
                const chosen = text.trim();
                if (chosen === "again")
                    root.startFocus(root.focusMinutes);
                else if (chosen === "pause")
                    root.startBreak(5);
            }
        }
    }

    // A restart of the shell must not leave do not disturb on
    Kept {
        id: focusFile

        name: "focus-session"
        folder: Paths.state
        onRead: root.focusMinutes = Number(focusFile.stored?.minutes) || 25
    }
}
