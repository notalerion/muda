// SPDX-License-Identifier: GPL-3.0-or-later
// A program that stays, says one JSON in each line and is told the same way. A line that is broken is not heard; with `who` the log tells it
// From: `Told` of shell/profiles/services/near.qml, and what cast, obs, search and system had of it
import QtQuick
import Quickshell.Io

Process {
    id: root

    property string who: ""

    signal heard(said: var)

    function tell(wish: var): void {
        if (root.running)
            root.write(`${JSON.stringify(wish)}\n`);
    }

    stdinEnabled: true
    stdout: SplitParser {
        onRead: line => {
            const said = Json.read(line, null, root.who);
            if (said)
                root.heard(said);
        }
    }
}
