// SPDX-License-Identifier: GPL-3.0-or-later
// Notices with buttons, and what was pressed on them. From: devices.qml and near.qml, which each had their own
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io

Scope {
    id: root

    required property string app
    readonly property int most: 20
    property var waiting: []

    // how: { buttons: [[key, words]], "default" is a press on the notice itself; pressed(key); over(): it is gone, pressed or not; about: for takeBack(), it waits until it is gone; app: another sender; quietable: the user may turn this sender off; options: more of notify-send }
    function tell(title: string, text: string, icon: string, how = {}): void {
        const buttons = [].concat(...(how.buttons ?? []).map(([key, words]) => ["-A", `${key}=${words}`]));
        // The oldest notice stays, its buttons do nothing any more
        root.waiting.slice(0, Math.max(0, root.waiting.length - root.most + 1)).forEach(n => n.running = false);
        root.waiting = [...root.waiting, notice.createObject(root, {
                about: how.about ?? "",
                pressed: how.pressed ?? null,
                gone: how.over ?? null,
                command: ["notify-send", "-a", how.app ?? root.app, "-i", icon, ...(how.quietable ? [] : ["-h", "boolean:x-muda:true"]), ...(how.options ?? []), ...(how.about ? ["-w"] : []), ...buttons, "--", title, root.plain(text)]
            })];
    }

    function lies(about: string): bool {
        return root.waiting.some(n => n.about === about);
    }

    // notify-send takes its notice back at an interrupt
    function takeBack(about: string): void {
        root.waiting.filter(n => n.about === about).forEach(n => n.signal(2));
    }

    // Names come from outside: they must not become markup
    function plain(text: string): string {
        return text.replace(/&/g, "&amp;").replace(/</g, "&lt;");
    }

    Component {
        id: notice

        Process {
            id: proc

            property string about: ""
            property var pressed: null
            property var gone: null

            running: true
            stdout: StdioCollector {
                id: answer
            }
            onRunningChanged: {
                if (!running)
                    Qt.callLater(proc.over);
            }

            function over(): void {
                const key = answer.text.trim();
                root.waiting = root.waiting.filter(n => n !== proc);
                if (key !== "")
                    proc.pressed?.(key);
                proc.gone?.();
                proc.destroy();
            }
        }
    }
}
