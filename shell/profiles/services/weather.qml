pragma ComponentBehavior: Bound

import QtQuick
import qs.services

QtObject {
    id: root

    property bool active: false
    property double lastReloadMs: 0

    onActiveChanged: {
        if (active)
            reload();
    }

    function isStale(): bool {
        if (!Weather.loc)
            return true;
        const latest = Math.max(root.lastReloadMs, Weather.readAt);
        return latest <= 0 || Date.now() - latest >= 900000;
    }

    function reload() {
        if (!root.active)
            return;
        const now = Date.now();
        if (Weather.loc && root.lastReloadMs > 0 && now - root.lastReloadMs < 900000)
            return;
        root.lastReloadMs = now;
        Weather.reload();
    }

    readonly property bool off: !Internet.weather

    function show(): void {
        Weather.show();
    }

    readonly property string city: root.active ? Weather.city : ""
    readonly property string temp: root.active ? Weather.temp : ""
    readonly property string icon: root.active ? Weather.icon : ""
    readonly property string description: root.active ? Weather.description : ""
    readonly property string feelsLike: root.active ? Weather.feelsLike : ""
    readonly property int humidity: root.active ? Weather.humidity : 0
    readonly property real windSpeed: root.active ? Weather.windSpeed : 0
    readonly property string sunrise: root.active ? Weather.sunrise : ""
    readonly property string sunset: root.active ? Weather.sunset : ""
    // Minutes of the day, -1: not known
    readonly property int rises: root.active ? root.minuteOf(Weather.cc?.sunrise) : -1
    readonly property int sets: root.active ? root.minuteOf(Weather.cc?.sunset) : -1

    function minuteOf(moment: var): int {
        const time = /(\d+):(\d+)$/.exec(String(moment ?? ""));
        return time ? Number(time[1]) * 60 + Number(time[2]) : -1;
    }

    // 0 at sunrise, 1 at sunset, below and above it is night. NaN: not known
    function daylight(date: date): real {
        return root.rises >= 0 && root.sets > root.rises ? (date.getHours() * 60 + date.getMinutes() - root.rises) / (root.sets - root.rises) : NaN;
    }

    // "9°C" as "9°" where there is little room, "" when it is not known
    function degrees(text: string): string {
        const value = parseInt(text);
        return isNaN(value) ? "" : `${value}°`;
    }

    // The next hours
    readonly property var hours: root.active ? (Weather.hourlyForecast ?? []).slice(0, 8).map(h => ({
        hour: Number(h.hour),
        temp: Weather.formatTemp(h.tempC),
        rain: Number(h.precipChance ?? 0),
        icon: String(h.icon ?? "")
    })) : []
    readonly property var forecast: root.active ? (Weather.forecast ?? []).map(f => ({
        date: String(f.date ?? ""),
        maxTemp: Weather.formatTemp(f.maxTempC),
        minTemp: Weather.formatTemp(f.minTempC),
        weatherCode: Number(f.weatherCode ?? 0),
        icon: String(f.icon ?? "")
    })) : []
}
