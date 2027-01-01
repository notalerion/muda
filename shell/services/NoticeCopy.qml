// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at the copy button of shell/components/widgets/notifs/NotifActions.qml, body only and with its marks
pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia.I18n
import Caelestia.Services
import qs.utils
import "../profiles/services/words.js" as Words

Singleton {
    id: root

    // keyOf() of the last one copied, for 3 seconds
    readonly property alias done: copied.shown

    readonly property int most: 4000

    function titleOf(note: var): string {
        return note.summary.slice(0, root.most).trim();
    }

    function bodyOf(note: var): string {
        return Words.withoutSite(note.body.slice(0, root.most), note.appName);
    }

    function textOf(note: var): string {
        return [root.titleOf(note), Words.plain(root.bodyOf(note))].filter(Boolean).join("\n");
    }

    function linkOf(note: var): string {
        return Words.firstLink(root.bodyOf(note)) || Words.firstLink(root.titleOf(note));
    }

    function keyOf(note: var, what: string): string {
        return `${note.id} ${what}`;
    }

    // [{ what, text }]
    function offer(note: var): var {
        if (!note || SessionManager.locked)
            return [];
        return [
            { what: "text", text: Tr.tr("Copy the text"), there: root.textOf(note) !== "" },
            { what: "link", text: Tr.tr("Copy the link"), there: root.linkOf(note) !== "" }
        ].filter(c => c.there).map(c => ({ what: c.what, text: root.done === root.keyOf(note, c.what) ? Tr.tr("Copied") : c.text }));
    }

    function take(note: var, what: string): void {
        if (!note || SessionManager.locked || secret.running)
            return;
        const text = root.textOf(note), key = root.keyOf(note, what);
        const copied = what === "link" ? root.linkOf(note).replace(/^mailto:/i, "") : text;
        if (Words.bringsCode(text)) {
            secret.start(copied, key);
        } else {
            Quickshell.clipboardText = copied;
            root.say(key);
        }
    }

    function say(key: string): void {
        copied.show(key);
    }

    Moment {
        id: copied

        interval: 3000
    }

    Process {
        id: secret

        property string text: ""
        property string key: ""

        function start(text: string, key: string): void {
            secret.text = text;
            secret.key = key;
            secret.stdinEnabled = true;
            secret.running = true;
        }

        command: ["wl-copy", "--sensitive", "--type", "text/plain;charset=utf-8"]
        onStarted: {
            secret.write(secret.text);
            secret.text = "";
            secret.stdinEnabled = false;
        }
        onExited: code => { // qmllint disable signal-handler-parameters
            if (code === 0)
                root.say(secret.key);
        }
    }
}
