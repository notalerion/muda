// SPDX-License-Identifier: GPL-3.0-only
// Adapted from end-4/dots-hyprland (GPL-3.0)
pragma Singleton

import Quickshell

Singleton {
    function format(str, ...args) {
        return String(str ?? "").replace(/{(\d+)}/g, (match, index) => typeof args[index] !== "undefined" ? args[index] : match);
    }

    function cleanMusicTitle(title) {
        if (!title)
            return "";
        let t = String(title);
        t = t.replace(/^ *\([^)]*\) */g, " ");
        t = t.replace(/^ *\[[^\]]*\] */g, " ");
        t = t.replace(/^ *\{[^\}]*\} */g, " ");
        t = t.replace(/^ *【[^】]*】/, "");
        t = t.replace(/^ *《[^》]*》/, "");
        t = t.replace(/^ *「[^」]*」/, "");
        t = t.replace(/^ *『[^』]*』/, "");
        return t.trim();
    }

    function toTitleCase(str) {
        return String(str ?? "").replace(/[-_]/g, " ").replace(/\w\S*/g, txt => txt.charAt(0).toUpperCase() + txt.slice(1).toLowerCase());
    }
}
