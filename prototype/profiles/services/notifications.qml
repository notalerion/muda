import QtQuick

QtObject {
    id: root

    property int count: 0
    property bool dnd: false
    property var list: []
    property var popups: []

    function dismiss(id) {}
    function dismissPopup(id) {}
    function invokeAction(id, actionId) {}
    function openLink(link: string): bool {
        const url = String(link ?? "").trim();
        return /^(?:https?|mailto):/i.test(url) && Qt.openUrlExternally(url);
    }

    function clearAll() {}
    readonly property bool muted: dnd
    function toggleDnd() {
        dnd = !dnd;
    }

    // Focus session: end in ms since 1970, 0 is none
    property real focusUntil: 0
    property real focusLeft: 0
    property int focusMinutes: 25
    property bool onBreak: false
    property string focusText: ""

    function startBreak(minutes) {}

    function startFocus(minutes) {
        focusUntil = Date.now() + minutes * 60000;
        dnd = true;
    }

    function endFocus() {
        focusUntil = 0;
        dnd = false;
    }
}
