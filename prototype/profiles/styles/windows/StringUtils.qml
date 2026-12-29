// SPDX-License-Identifier: GPL-3.0-only
// Adapted from end-4/dots-hyprland (GPL-3.0)
pragma Singleton

import Quickshell

Singleton {
    function format(str, ...args) {
        return String(str ?? "").replace(/{(\d+)}/g, (match, index) => typeof args[index] !== "undefined" ? args[index] : match);
    }

    function getDomain(url) {
        const match = String(url ?? "").match(/^(?:https?:\/\/)?(?:www\.)?([^\/]+)/);
        return match ? match[1] : null;
    }

    function getBaseUrl(url) {
        const match = String(url ?? "").match(/^(https?:\/\/[^\/]+)(\/.*)?$/);
        return match ? match[1] : null;
    }

    function shellSingleQuoteEscape(str) {
        return String(str ?? "").replace(/'/g, "'\\''");
    }

    function splitMarkdownBlocks(markdown) {
        const src = String(markdown ?? "");
        const regex = /```(\w+)?\n([\s\S]*?)```|<think>([\s\S]*?)<\/think>/g;
        const result = [];
        let lastIndex = 0;
        let match;
        while ((match = regex.exec(src)) !== null) {
            if (match.index > lastIndex) {
                const text = src.slice(lastIndex, match.index);
                if (text.trim())
                    result.push({ type: "text", content: text });
            }
            if (match[0].startsWith("```")) {
                if (match[2] && match[2].trim())
                    result.push({ type: "code", lang: match[1] || "", content: match[2], completed: true });
            } else if (match[0].startsWith("<think>")) {
                if (match[3] && match[3].trim())
                    result.push({ type: "think", content: match[3], completed: true });
            }
            lastIndex = regex.lastIndex;
        }
        if (lastIndex < src.length) {
            const text = src.slice(lastIndex);
            if (text.trim())
                result.push({ type: "text", content: text });
        }
        return result;
    }

    function escapeBackslashes(str) {
        return String(str ?? "").replace(/\\/g, "\\\\");
    }

    function wordWrap(str, maxLen) {
        if (!str)
            return "";
        const words = String(str).split(" ");
        const lines = [];
        let current = "";
        for (let i = 0; i < words.length; ++i) {
            if ((current + (current.length > 0 ? " " : "") + words[i]).length > maxLen) {
                if (current.length > 0)
                    lines.push(current);
                current = words[i];
            } else {
                current += (current.length > 0 ? " " : "") + words[i];
            }
        }
        if (current.length > 0)
            lines.push(current);
        return lines.join("\n");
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

    function friendlyTimeForSeconds(seconds) {
        if (isNaN(seconds) || seconds < 0)
            return "0:00";
        const total = Math.floor(seconds);
        const h = Math.floor(total / 3600);
        const m = Math.floor((total % 3600) / 60);
        const s = total % 60;
        if (h > 0)
            return `${h}:${m.toString().padStart(2, "0")}:${s.toString().padStart(2, "0")}`;
        return `${m}:${s.toString().padStart(2, "0")}`;
    }

    function escapeHtml(str) {
        if (typeof str !== "string")
            return str;
        return str.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/"/g, "&quot;").replace(/'/g, "&#39;");
    }

    function cleanCliphistEntry(str) {
        return String(str ?? "").replace(/^\d+\t/, "");
    }

    function stringListContainsSubstring(str, substrings) {
        const s = String(str ?? "");
        for (let i = 0; i < substrings.length; ++i) {
            if (s.includes(substrings[i]))
                return true;
        }
        return false;
    }

    function cleanPrefix(str, prefix) {
        const s = String(str ?? "");
        if (s.startsWith(prefix))
            return s.slice(prefix.length);
        return s;
    }

    function cleanOnePrefix(str, prefixes) {
        const s = String(str ?? "");
        for (let i = 0; i < prefixes.length; ++i) {
            if (s.startsWith(prefixes[i]))
                return s.slice(prefixes[i].length);
        }
        return s;
    }

    function toTitleCase(str) {
        return String(str ?? "").replace(/[-_]/g, " ").replace(/\w\S*/g, txt => txt.charAt(0).toUpperCase() + txt.slice(1).toLowerCase());
    }
}
