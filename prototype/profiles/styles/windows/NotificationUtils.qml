// SPDX-License-Identifier: GPL-3.0-only
// Adapted from end-4/dots-hyprland (GPL-3.0)
pragma Singleton

import QtQuick
import Quickshell

Singleton {
    function findSuitableMaterialSymbol(summary) {
        const s = String(summary ?? "");
        const defaultType = "chat";
        if (s.length === 0)
            return defaultType;

        const keywordsToTypes = {
            "reboot": "restart_alt",
            "record": "screen_record",
            "battery": "power",
            "power": "power",
            "screenshot": "screenshot_monitor",
            "welcome": "waving_hand",
            "time": "schedule",
            "installed": "download",
            "configuration reloaded": "reset_wrench",
            "unable": "question_mark",
            "couldn't": "question_mark",
            "config": "reset_wrench",
            "update": "update",
            "control": "settings",
            "music": "queue_music",
            "install": "deployed_code_update",
            "input": "keyboard_alt",
            "preedit": "keyboard_alt",
            "startswith:file": "folder_copy"
        };

        const lowerSummary = s.toLowerCase();
        for (const [keyword, type] of Object.entries(keywordsToTypes)) {
            if (keyword.startsWith("startswith:")) {
                const prefix = keyword.slice("startswith:".length);
                if (lowerSummary.startsWith(prefix))
                    return type;
            } else if (lowerSummary.includes(keyword)) {
                return type;
            }
        }
        return defaultType;
    }

    function getFriendlyNotifTimeString(timestamp) {
        if (!timestamp)
            return "";
        const messageTime = new Date(timestamp);
        if (isNaN(messageTime.getTime()))
            return String(timestamp);
        const now = new Date();
        const diffMs = now.getTime() - messageTime.getTime();

        if (diffMs < 60000)
            return "Now";

        if (messageTime.toDateString() === now.toDateString()) {
            const diffMinutes = Math.floor(diffMs / 60000);
            const diffHours = Math.floor(diffMs / 3600000);
            return diffHours > 0 ? `${diffHours}h` : `${diffMinutes}m`;
        }

        if (messageTime.toDateString() === new Date(now.getTime() - 86400000).toDateString())
            return "Yesterday";

        return Qt.locale(Qt.locale().dateFormat(Locale.ShortFormat).toLowerCase().startsWith("d") ? "en_GB" : "en_US").toString(messageTime, "d MMMM");
    }

    function processNotificationBody(body, appName) {
        let processedBody = String(body ?? "");
        if (appName) {
            const lowerApp = String(appName).toLowerCase();
            const chromiumBrowsers = ["brave", "chrome", "chromium", "vivaldi", "opera", "edge"];
            if (chromiumBrowsers.some(name => lowerApp.includes(name))) {
                const lines = processedBody.split("\n\n");
                if (lines.length > 1 && lines[0].startsWith("<a"))
                    processedBody = lines.slice(1).join("\n\n");
            }
        }
        return processedBody.replace(/<img/gi, "\n\n<img");
    }
}
