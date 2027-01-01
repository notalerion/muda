// SPDX-License-Identifier: GPL-3.0-or-later
// Windows draws its flat icons with the font Segoe Fluent Icons. This takes the owner's own copy, if
// there is one in the private folder; without it the free Fluent icons in icons/ are drawn.
pragma Singleton

import QtQuick
import Quickshell

Singleton {
    id: root

    readonly property string family: loader.status === FontLoader.Ready ? loader.name : ""
    readonly property var codes: ({
            "sleep": 0xe708, "hibernate": 0xe823, "snip-rectangle": 0xf407, "snip-window": 0xf7ed, "snip-full-screen": 0xe9a6, "camera": 0xe722, "video": 0xe714, "eyedropper": 0xef3c, "power": 0xe7e8, "eye": 0xf78d, "arrow-right": 0xe72a,
            "accessibility": 0xe776, "add": 0xe710, "airplane": 0xe709, "arrow-counterclockwise": 0xe72c, "arrow-left": 0xe72b,
            "battery-saver": 0xebb6, "bluetooth": 0xe702, "bluetooth-connected": 0xe702, "cast": 0xec15, "caret-down": 0xeddc, "caret-up": 0xeddb,
            "checkmark": 0xe73e, "chevron-down": 0xe70d, "chevron-left": 0xe76b, "chevron-right": 0xe76c, "chevron-up": 0xe70e,
            "color": 0xe790, "desktop": 0xe7f4, "dismiss": 0xe711, "ethernet": 0xe839, "headphones": 0xe7f6, "laptop": 0xe7f8, "mic": 0xe720,
            "mic-off": 0xf781, "mic-on": 0xe720, "more": 0xe712, "music-note-2": 0xe8d6, "next": 0xe893, "pause": 0xe769,
            "pause-filled": 0xf8ae, "play": 0xe768, "play-filled": 0xf5b0, "previous": 0xe892, "project": 0xebc6,
            "settings": 0xe713, "wrench": 0xe90f, "stop": 0xe71a, "stop-filled": 0xee95, "speaker": 0xe995, "speaker-1": 0xe993, "speaker-mute": 0xe74f, "speaker-none": 0xe992,
            "options": 0xf4c3, "subtract": 0xe738, "weather-moon": 0xf08c, "weather-sunny": 0xe706, "wifi-1": 0xe701,
            "zoom-in": 0xe8a3, "globe-prohibited": 0xf384, "lock-closed": 0xe72e, "info": 0xe946, "print": 0xe749,
            "phone": 0xe8ea, "keyboard": 0xe92e, "xbox-controller": 0xe7fc, "cursor": 0xe962, "clipboard": 0xf0e3
        })

    // The character, or "" when the font or the icon is missing
    function text(icon: string, filled: bool): string {
        const code = root.family === "" ? 0 : (filled ? root.codes[`${icon}-filled`] : 0) || root.codes[icon] || 0;
        return code ? String.fromCharCode(code) : "";
    }

    // Eleven steps each: on battery, charging, energy saver
    function battery(percent: real, charging: bool, saver: bool): string {
        if (root.family === "")
            return "";
        return String.fromCharCode((charging ? 0xebab : saver ? 0xebb6 : 0xeba0) + Math.max(0, Math.min(10, Math.round(percent / 10))));
    }

    FontLoader {
        id: loader

        source: Looks.services?.system?.iconFont ?? ""
    }
}
