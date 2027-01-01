// SPDX-License-Identifier: GPL-3.0-or-later
// Says that devices of these kinds (subsystems of the kernel) came or went, once it has been calm for a moment.
// From: shell/profiles/services/inputs.qml
import QtQuick
import Quickshell.Io

Process {
    id: root

    required property list<string> kinds
    property list<string> events: ["add", "remove"]
    property int calm: 500

    signal changed

    command: ["setpriv", "--pdeathsig", "TERM", "udevadm", "monitor", "--udev", ...root.kinds.map(kind => `--subsystem-match=${kind}`)]
    stdout: SplitParser {
        onRead: line => {
            if (root.events.some(event => line.includes(` ${event} `)))
                soon.restart();
        }
    }

    readonly property Timer soon: Timer {
        id: soon

        interval: root.calm
        onTriggered: root.changed()
    }
}
