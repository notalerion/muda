pragma ComponentBehavior: Bound

import QtQuick
import qs.services

QtObject {
    id: root

    property bool active: false
    property bool twelve: false

    readonly property date date: root.active ? Time.date : new Date(0)
    readonly property int hours: root.active ? Time.hours : 0
    readonly property int minutes: root.active ? Time.minutes : 0
    readonly property string timeText: root.active ? root.time(root.date) : ""
    readonly property string stackedTimeText: root.active ? `${root.hour(root.date).padStart(2, "0")}\n${Qt.formatTime(root.date, "mm")}` : ""
    readonly property string dateText: root.active ? Time.format("yyyy-MM-dd") : ""

    function time(date: date): string {
        return Qt.formatTime(date, root.twelve ? "h:mm AP" : "HH:mm");
    }

    function timeWithSeconds(date: date): string {
        return Qt.formatTime(date, root.twelve ? "h:mm:ss AP" : "HH:mm:ss");
    }

    function hour(date: date): string {
        return root.twelve ? String(date.getHours() % 12 || 12) : Qt.formatTime(date, "HH");
    }
}
