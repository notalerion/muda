pragma ComponentBehavior: Bound

import QtQuick
import qs.services

QtObject {
    id: root

    property bool active: false

    readonly property date date: root.active ? Time.date : new Date(0)
    readonly property int hours: root.active ? Time.hours : 0
    readonly property int minutes: root.active ? Time.minutes : 0
    readonly property string timeText: root.active ? Time.format("HH:mm") : ""
    readonly property string stackedTimeText: root.active ? Time.format("HH\nmm") : ""
    readonly property string dateText: root.active ? Time.format("yyyy-MM-dd") : ""
}
