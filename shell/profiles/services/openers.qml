// SPDX-License-Identifier: GPL-3.0-or-later
// "You have new apps that can open this type of file": looks when the list of programs changes.
// Same file in shell/profiles/services and prototype/profiles/services.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.utils

Scope {
    id: root

    property var tr: text => text

    // The user wants to choose
    signal choose

    HelperProcess {
        id: helper

        script: `file://${Quickshell.env("MUDA_MODULES_ROOT") || Quickshell.shellPath("../modules")}/../build/plugins/muda-core`
    }

    Connections {
        target: Programs

        function onRevisionChanged(): void {
            settled.restart();
        }
    }

    // An installation changes the list several times
    Timer {
        id: settled

        interval: 5000
        running: true
        onTriggered: helper.call(["openers"], said => {
            if (!said.ok || said.new.length === 0)
                return;
            const names = said.new.slice(0, 3).map(n => n.name).join(", ").replace(/&/g, "&amp;").replace(/</g, "&lt;");
            // It runs as long as its message lies in the centre
            notice.running = false;
            notice.command = ["notify-send", "-a", root.tr("Default apps"), "-i", "preferences-desktop-default-applications", "-A", `default=${root.tr("Choose")}`, "--", root.tr("You have new apps that can open this type of file"), names];
            notice.running = true;
        }, null)
    }

    Process {
        id: notice

        stdout: StdioCollector {
            id: answer
        }
        onExited: { // qmllint disable signal-handler-parameters
            if (answer.text.trim() === "default")
                root.choose();
        }
    }
}
