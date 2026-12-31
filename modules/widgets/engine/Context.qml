// SPDX-License-Identifier: GPL-3.0-or-later
// What a widget gets as `w`. docs/WIDGETS.md is its promise: add, never rename
import QtQuick

QtObject {
    id: root

    required property var engine
    required property string key
    // Tried out in the gallery: { id, size }; keeps nothing
    property var trial: null
    // Seen right now. Work only while it is true
    property bool live: false
    property string screen: ""
    // Pixels of the screen for one of the drawing, in pixel art
    property real unit: 1
    // Device pixels per logical pixel of the widget, including card zoom
    property real pixelScale: 1
    property var trialSettings: ({})

    readonly property var item: root.trial ?? root.engine.item(root.key)
    readonly property string id: root.item?.id ?? ""
    readonly property var info: root.engine.info(root.id)
    readonly property string size: root.item?.size ?? "medium"
    readonly property bool small: root.size === "small"
    readonly property bool large: root.size === "large"
    readonly property var settings: Object.assign({}, root.engine.defaults(root.id), root.trial ? root.trialSettings : root.item?.settings)
    readonly property var services: root.engine.services
    readonly property bool twelve: root.settings.twelve === true || root.services?.clock?.twelve === true
    readonly property var look: root.engine.look
    readonly property var locale: root.engine.locale
    // Shared by all widgets of this kind
    readonly property var store: root.engine.data[root.id] ?? ({})

    function tr(text: string): string {
        return root.engine.tr(text);
    }

    // One setting of this widget; also what it wants to keep for itself
    function set(name: string, value: var): void {
        if (root.trial)
            root.trialSettings = Object.assign({}, root.trialSettings, { [name]: value });
        else
            root.engine.set(root.key, name, value);
    }

    function save(value: var): void {
        root.engine.save(root.id, value);
    }

    // done(answer) at once with the last answer, and again when that was older than `seconds`
    function ask(args: var, seconds: real, done: var): void {
        root.engine.ask(args, seconds, said => {
            if (root) // the widget may be gone by now
                done(said);
        });
    }

    function openLink(address: string): void {
        if (/^https?:\/\//.test(address))
            Qt.openUrlExternally(address);
    }

    function openFile(path: string): void {
        if (path.startsWith("/"))
            Qt.openUrlExternally("file://" + path.split("/").map(encodeURIComponent).join("/"));
    }

    // "Wednesday, December 30", in the order of the language
    function longDate(date: date): string {
        return root.engine.longDate(date);
    }

    function timeText(ms: real): string {
        return root.services?.clock?.time(new Date(ms)) ?? "";
    }

    function clockText(date: date): string {
        return Qt.formatTime(date, root.twelve ? "h:mm AP" : "HH:mm").split(" ")[0];
    }

    function age(ms: real): string {
        const minutes = Math.max(0, Math.round((Date.now() - ms) / 60000));
        return minutes < 1 ? root.tr("now") : minutes < 60 ? root.tr("%1 min").arg(minutes) : minutes < 1440 ? root.tr("%1 h").arg(Math.round(minutes / 60)) : root.tr("%1 d").arg(Math.round(minutes / 1440));
    }
}
