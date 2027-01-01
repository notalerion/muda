pragma ComponentBehavior: Bound

import QtQuick
import Caelestia.I18n
import qs.services

QtObject {
    id: root

    property bool active: false
    property var form: "region"
    required property var setForm

    readonly property bool regionTwelve: Qt.locale().timeFormat(Locale.ShortFormat).toLowerCase().includes("a")
    readonly property bool twelve: root.form === "region" ? root.regionTwelve : root.form
    readonly property var forms: [
        { text: Tr.tr("As the region has it (%1)").arg(Qt.formatTime(new Date(2000, 0, 1, 14, 9), root.regionTwelve ? "h:mm AP" : "HH:mm")), value: "region" },
        { text: Tr.tr("12 hours"), value: true },
        { text: Tr.tr("24 hours"), value: false }
    ]
    readonly property string formsText: Tr.tr("Another region counts after you sign in again")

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
