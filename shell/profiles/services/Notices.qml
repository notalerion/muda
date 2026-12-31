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

    // how: { buttons: [[key, words]], "default" is a press on the notice itself; pressed(key); about: for takeBack(); options: more of notify-send }
    function tell(title: string, text: string, icon: string, how = {}): void {
        const buttons = [].concat(...(how.buttons ?? []).map(([key, words]) => ["-A", `${key}=${words}`]));
        // The oldest notice stays, its buttons do nothing any more
        if (root.waiting.length >= root.most)
            root.waiting[0].running = false;
        root.waiting = [...root.waiting, notice.createObject(root, {
                about: how.about ?? "",
                pressed: how.pressed ?? null,
                command: ["notify-send", "-a", root.app, "-i", icon, ...(how.options ?? []), ...buttons, "--", title, root.plain(text)]
            })];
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

            running: true
            stdout: StdioCollector {
                id: answer
            }
            onExited: { // qmllint disable signal-handler-parameters
                const key = answer.text.trim();
                root.waiting = root.waiting.filter(n => n !== proc);
                if (key !== "")
                    proc.pressed?.(key);
                proc.destroy();
            }
        }
    }
}
