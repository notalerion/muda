// SPDX-License-Identifier: GPL-3.0-or-later
// One PipeWire filter as a program of its own: starts again when it falls, five times, and ends with the shell.
import QtQuick
import Quickshell.Io

Process {
    id: root

    required property string folder
    required property string subject
    required property string module
    property int falls: 0
    readonly property Timer again: Timer {
        interval: 3000
        onTriggered: root.running = true
    }

    signal gaveUp

    Component.onCompleted: {
        command = ["setpriv", "--pdeathsig", "TERM", "sh", "-c", `umask 077; dir=\${XDG_RUNTIME_DIR:?}/$1; mkdir -p "$dir"
            file=$dir/$(printf %s "$2" | cksum | cut -d " " -f 1).conf
            printf %s "$3" >"$file"; exec pipewire -c "$file"`, "sh", root.folder, root.subject, `context.properties = { log.level = 1 }
context.spa-libs = { audio.convert.* = audioconvert/libspa-audioconvert support.* = support/libspa-support }
context.modules = [
  { name = libpipewire-module-rt args = { } flags = [ ifexists nofail ] }
  { name = libpipewire-module-protocol-native }
  { name = libpipewire-module-client-node }
  { name = libpipewire-module-adapter }
${root.module}
]
`];
        running = true;
    }
    stderr: SplitParser {
        onRead: line => console.warn(`${root.folder}: ${line}`)
    }
    onExited: code => { // qmllint disable signal-handler-parameters
        console.warn(`${root.folder} ended with ${code}`);
        if (++root.falls <= 5)
            root.again.restart();
        else
            root.gaveUp();
    }
}
