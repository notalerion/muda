// SPDX-License-Identifier: GPL-3.0-or-later
pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.utils

// The picture of the user, for every style: the one of AccountsService (also the sign-in screen
// shows it), then ~/.face.icon, then ~/.face. "" without one.
Singleton {
    id: root

    // Carries the time of the file, so that a new picture under the same name is drawn at once
    property string source: ""

    readonly property var places: [Quickshell.env("MUDA_USER_AVATAR"), `/var/lib/AccountsService/icons/${Quickshell.env("USER")}`, `${Paths.home}/.face.icon`, `${Paths.home}/.face`].filter(Boolean).map(String)
    property bool again: false

    function refresh(): void {
        if (probe.running)
            root.again = true;
        else
            probe.running = true;
    }

    // Chosen in the dashboard, which keeps it in ~/.face. AccountsService takes no videos and
    // nothing above 1 MB: then its old picture goes, or it would hide the new one
    function choose(path: string): void {
        const helper = Quickshell.shellPath("profiles/services/accounts.py");
        setter.command = ["sh", "-c", 'case $(file -bL --mime-type -- "$2") in image/*) python3 "$1" picture "$2" | grep -q "\\"ok\\": true" && exit ;; esac; python3 "$1" picture ""', "sh", helper, path];
        setter.running = true;
    }

    Component.onCompleted: root.refresh()

    Process {
        id: probe

        command: ["sh", "-c", 'for f; do [ -r "$f" ] && [ -s "$f" ] && stat -Lc "%Y%s %n" -- "$f" && exit; done', "sh", ...root.places]
        stdout: StdioCollector {
            onStreamFinished: {
                const [, stamp, file] = text.trim().match(/^(\d+) (.+)$/) ?? [];
                root.source = file ? `file://${file.split("/").map(encodeURIComponent).join("/")}?${stamp}` : "";
            }
        }
        onExited: { // qmllint disable signal-handler-parameters
            if (root.again) {
                root.again = false;
                Qt.callLater(root.refresh);
            }
        }
    }

    Process {
        id: setter

        onExited: root.refresh() // qmllint disable signal-handler-parameters
    }

    // Only watched, never read into memory
    Instantiator {
        model: root.places

        FileView {
            required property string modelData

            path: modelData
            preload: false
            printErrors: false
            watchChanges: true
            onFileChanged: root.refresh()
        }
    }
}
