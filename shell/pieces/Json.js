// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at JsonAdapter of Quickshell, which reads whole files with declared keys only, no lines and no answers
.pragma library

// What `text` says, or `usual`. With `who` a text that is broken is told in the log; an empty one never is
function read(text, usual, who) {
    if (text.trim() === "")
        return usual;
    try {
        return JSON.parse(text);
    } catch (e) {
        if (who)
            console.warn(`${who}: no JSON: ${e.message}`);
        return usual;
    }
}
