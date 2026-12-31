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

    readonly property string city: root.active ? Weather.city : ""
    readonly property string temp: root.active ? Weather.temp : ""
    readonly property string icon: root.active ? Weather.icon : ""
    readonly property string description: root.active ? Weather.description : ""
    readonly property string feelsLike: root.active ? Weather.feelsLike : ""
    readonly property int humidity: root.active ? Weather.humidity : 0
    readonly property real windSpeed: root.active ? Weather.windSpeed : 0
    readonly property string sunrise: root.active ? Weather.sunrise : ""
    readonly property string sunset: root.active ? Weather.sunset : ""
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
