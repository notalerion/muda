// SPDX-License-Identifier: GPL-3.0-or-later
// Says something only when a disk changes. From: DiskState.qml
import Quickshell.Io

Process {
    id: root

    signal changed

    running: true
    command: ["setpriv", "--pdeathsig", "TERM", "gdbus", "monitor", "--system", "--dest", "org.freedesktop.UDisks2"]
    stdout: SplitParser {
        onRead: line => {
            if (/InterfacesAdded|InterfacesRemoved|MountPoints|CleartextDevice|IdLabel|Configuration|is owned by/.test(line))
                root.changed();
        }
    }
}
