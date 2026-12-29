// SPDX-License-Identifier: GPL-3.0-only
// Adapted from end-4/dots-hyprland (GPL-3.0)
pragma Singleton

import QtQuick
import Quickshell

Singleton {
    id: root

    property var services: null

    function pathForName(iconName) {
        return `${Looks.iconsPath}/${iconName}.svg`;
    }

    function wifiIconForStrength(strength) {
        const s = Number(strength ?? 0);
        if (s > 75)
            return "wifi-1";
        if (s > 50)
            return "wifi-2";
        if (s > 25)
            return "wifi-3";
        return "wifi-4";
    }

    // As in the notification area: what is really used, and the globe when nothing works.
    // fluentui-system-icons has no cable with a warning, so that is the globe with one
    property string internetIcon: {
        const net = root.services?.network;
        if (!net)
            return "wifi-1";
        if (net.airplane && !net.connected)
            return "airplane";
        if (!net.connected)
            return "globe-prohibited";
        if (net.online === false)
            return "globe-warning";
        return net.type === "ethernet" ? "ethernet" : root.wifiIconForStrength(net.strength);
    }

    // Of the Wi-Fi tile, whatever the cable does
    property string wifiIcon: {
        const net = root.services?.network;
        if (!net || !net.wifiEnabled)
            return "wifi-off";
        return net.ssid ? root.wifiIconForStrength(net.strength) : "wifi-1";
    }

    property string batteryIcon: {
        const pwr = root.services?.power;
        if (!pwr)
            return "battery-full";
        if (pwr.charging)
            return "battery-charge";
        const pct = Number(pwr.batteryPercent ?? 100);
        if (pct <= 10)
            return "battery-warning";
        if (pct >= 90)
            return "battery-full";
        return "battery-0";
    }

    property string batteryLevelIcon: {
        const pwr = root.services?.power;
        const pct = Number(pwr?.batteryPercent ?? 100);
        const discreteLevel = Math.max(0, Math.ceil(pct / 10));
        return `battery-${discreteLevel > 9 ? "full" : discreteLevel}`;
    }

    property string volumeIcon: {
        const aud = root.services?.audio;
        const muted = Boolean(aud?.muted ?? false);
        const volume = Number(aud?.volume ?? 0);
        if (muted)
            return "speaker-mute";
        if (volume <= 0)
            return "speaker-none";
        if (volume < 0.5)
            return "speaker-1";
        return "speaker";
    }

    property string micIcon: {
        const muted = Boolean(root.services?.audio?.micMuted ?? false);
        return muted ? "mic-off" : "mic";
    }

    property string bluetoothIcon: {
        const bt = root.services?.bluetooth;
        return Number(bt?.connectedCount ?? 0) > 0 ? "bluetooth-connected" : "bluetooth";
    }

    property string nightLightIcon: "weather-moon-off"

    property string notificationsIcon: {
        const dnd = Boolean(root.services?.notifications?.dnd ?? false);
        return dnd ? "alert-snooze" : "alert";
    }

    property string powerProfileIcon: {
        const prof = String(root.services?.power?.profile ?? "balanced").toLowerCase();
        if (prof.includes("saver") || prof.includes("power-saver"))
            return "leaf-two";
        if (prof.includes("perf"))
            return "fire";
        return "flash-on";
    }

    function audioDeviceIcon(node) {
        if (!node)
            return "speaker";
        if (node.isSink === false)
            return "mic-on";
        const label = `${node.nickname ?? ""} ${node.description ?? ""} ${node.name ?? ""}`;
        if (/monitor|hdmi/i.test(label))
            return "desktop-speaker";
        if (/headset|headphone|bluez|wireless/i.test(label))
            return "headphones";
        return "speaker";
    }

    function audioAppIcon(node) {
        if (!node)
            return "";
        const iconProp = node.iconName ?? node.properties?.["application.icon-name"] ?? node.properties?.["node.name"] ?? node.name ?? "";
        if (root.services?.apps?.iconFor) {
            const resolved = root.services.apps.iconFor(iconProp);
            if (resolved)
                return resolved;
        }
        return String(iconProp);
    }

    function bluetoothDeviceIcon(device) {
        const systemIconName = String(device?.icon ?? "").toLowerCase();
        const kinds = [["headset", "headset"], ["headphone", "headphones"], ["audio", "speaker"], ["phone", "phone"], ["keyboard", "keyboard"],
            ["mouse", "cursor"], ["gaming", "xbox-controller"], ["tablet", "inking-tool"], ["print", "print"], ["camera", "camera"], ["watch", "smartwatch"], ["computer", "phone-laptop"], ["video", "desktop"]];
        for (const [part, icon] of kinds) {
            if (systemIconName.includes(part))
                return icon;
        }
        return "bluetooth";
    }

    function fluentFromMaterial(icon) {
        switch (icon) {
        case "calculate":
            return "calculator";
        case "keyboard_return":
            return "arrow-enter-left";
        case "open_in_new":
            return "open";
        case "settings_suggest":
            return "wand";
        case "terminal":
            return "app-generic";
        case "travel_explore":
            return "globe-search";
        case "keep":
            return "pin";
        case "keep_off":
            return "pin-off";
        default:
            return "apps";
        }
    }

    function guessIconForName(name) {
        const lowerName = String(name ?? "").toLowerCase();
        if (lowerName.includes("app") || lowerName.includes("desktop"))
            return "apps";
        if (lowerName.includes("news"))
            return "news";
        if (lowerName.includes("new") || lowerName.includes("create") || lowerName.includes("add"))
            return "add";
        if (lowerName.includes("open"))
            return "open";
        if (lowerName.includes("friends") || lowerName.includes("contact") || lowerName.includes("family"))
            return "people";
        if (lowerName.includes("community"))
            return "people-team";
        if (lowerName.includes("library"))
            return "library";
        if (lowerName.includes("setting"))
            return "settings";
        if (lowerName.includes("gallery"))
            return "image-copy";
        if (lowerName.includes("server"))
            return "server";
        if (lowerName.includes("picture") || lowerName.includes("photo") || lowerName.includes("image"))
            return "image";
        if (lowerName.includes("store") || lowerName.includes("shop"))
            return "shopping-bag";
        if (lowerName.includes("record") || lowerName.includes("capture"))
            return "record";
        if (lowerName.includes("screen") || lowerName.includes("display") || lowerName.includes("monitor"))
            return "desktop";
        return "apps";
    }

    // From sunrise to sunset; the weather service gives them as "2026-12-29 07:42" or "07:42"
    readonly property bool isNight: {
        const minutesOf = text => {
            const time = /(\d{1,2}):(\d{2})\s*$/.exec(String(text ?? ""));
            return time ? Number(time[1]) * 60 + Number(time[2]) : -1;
        };
        const now = Number(root.services?.clock?.hours ?? 12) * 60 + Number(root.services?.clock?.minutes ?? 0);
        const rise = minutesOf(root.services?.weather?.sunrise);
        const set = minutesOf(root.services?.weather?.sunset);
        return rise >= 0 && set > rise ? now < rise || now >= set : now < 360 || now >= 1200;
    }

    // Coloured picture for a condition of the weather service (Material names), "" when unknown.
    // One set for taskbar, widgets and lock screen
    function weatherPicture(name: string, night: bool): string {
        const file = /thunder|storm/.test(name) ? "thunderstorm"
            : /snow|ice|hail|sleet/.test(name) ? "snow"
            : /rain|drizzle|shower/.test(name) ? "rain"
            : /fog|mist|haze/.test(name) ? "cloudy"
            : /partly/.test(name) ? (night ? "partly-cloudy-night" : "partly-cloudy-day")
            : /cloud_alert|cloud_off/.test(name) ? ""
            : /cloud|overcast/.test(name) ? "cloudy"
            : /clear|sun/.test(name) ? (night ? "clear-night" : "sunny") : "";
        return file === "" ? "" : `${Looks.iconsPath}/weather/${file}.png`;
    }
}
