// SPDX-License-Identifier: GPL-3.0-or-later
// From: equaliser.qml, unheard.qml, soundNames.qml and HeadphonesOut.qml, which each ran their own `pactl subscribe`.
pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.utils

Singleton {
    id: root

    property list<string> listeners: []

    signal began
    signal happened(line: string)

    function listen(who: string, on: bool): void {
        const others = root.listeners.filter(each => each !== who);
        root.listeners = on ? [...others, who] : others;
    }

    Companion {
        wanted: root.listeners.length > 0
        command: ["setpriv", "--pdeathsig", "TERM", "env", "LC_ALL=C.UTF-8", "pactl", "subscribe"]
        stdout: SplitParser {
            onRead: line => root.happened(line)
        }
        onStarted: root.began()
    }
}
