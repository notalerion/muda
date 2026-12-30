// SPDX-License-Identifier: GPL-3.0-or-later
// The words of a notification without their HTML
// New: out of NoteCard, because the island needs it too
pragma Singleton

import Quickshell

Singleton {
    function of(body: var): string {
        const names = { amp: "&", lt: "<", gt: ">", quot: "\"", apos: "'", nbsp: " " };
        return String(body ?? "").replace(/<br\s*\/?>/gi, "\n").replace(/<\/?[a-zA-Z][^>]*>/g, "").replace(/&(#x[0-9a-fA-F]+|#\d+|[a-zA-Z]+);/g, (all, word) => {
            const low = word.toLowerCase();
            if (names[low])
                return names[low];
            const code = low.startsWith("#x") ? parseInt(low.slice(2), 16) : low.startsWith("#") ? parseInt(low.slice(1), 10) : 0;
            return code > 0 && code <= 0x10ffff ? String.fromCodePoint(code) : all;
        }).trim();
    }
}
