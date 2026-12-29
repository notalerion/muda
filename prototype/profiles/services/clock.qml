import QtQuick
import Quickshell

Scope {
    id: root

    SystemClock {
        id: sysClock

        precision: SystemClock.Minutes
        enabled: true
    }

    readonly property date date: sysClock.date
    readonly property int hours: sysClock.hours
    readonly property int minutes: sysClock.minutes
    readonly property string timeText: Qt.formatTime(sysClock.date, "HH:mm")
    readonly property string stackedTimeText: Qt.formatTime(sysClock.date, "HH\nmm")
    readonly property string dateText: Qt.formatDate(sysClock.date, "yyyy-MM-dd")
}
