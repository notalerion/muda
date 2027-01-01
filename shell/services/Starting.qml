// SPDX-License-Identifier: GPL-3.0-or-later
// Programs between the click and their first window, for the bar of every style.
// New: looked at KDE's launch feedback (kwin, plasma-workspace), mutter's startup sequences and the startup-notification spec
pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Caelestia.Models
import qs.utils

Singleton {
    id: root

    readonly property int quick: 500
    readonly property int longest: 15000 // as mutter, STARTUP_TIMEOUT_MS
    readonly property int afterHandover: 5000 // as KDE's launch feedback

    readonly property var outlivesItsWatcher: ["bash", "-c", 'set -m; "$@" </dev/null >/dev/null 2>&1 & wait $!', "starting"]

    property var all: []
    readonly property var shown: root.all.filter(s => s.slow).map(s => ({ id: s.program, screen: s.screen }))

    signal failed(name: string, again: var, openly: var)

    function run(id: string, name: string, how: var): void {
        if (!how.another && root.all.some(s => s.program === id && s.running))
            return;
        const told = {
            program: id,
            name: name,
            screen: Hypr.focusedMonitor?.name ?? "",
            anyWindow: how.anyWindow === true,
            again: () => root.run(id, name, how),
            openly: () => AppRun.inTerminal(how.command, how.directory),
            command: [...root.outlivesItsWatcher, ...how.command],
            environment: how.environment ?? ({})
        };
        if (how.directory)
            told.workingDirectory = String(how.directory);
        root.all = [...root.all, start.createObject(root, told)];
    }

    function idOf(windowClass: string): string {
        if (windowClass === "")
            return "";
        const entry = ProgramFiles.byId(windowClass) ?? ProgramFiles.heuristicLookup(windowClass) ?? ProgramFiles.byId(Icons.apps.idOf(windowClass));
        return String(entry?.id ?? "");
    }

    function hasWindow(id: string): bool {
        return Object.values(Hypr.windowFacts).some(f => root.idOf(String(f.ipc?.class ?? "")) === id);
    }

    function awaited(): var {
        return root.all.map(s => ({ program: s.program, anyWindow: s.anyWindow }));
    }

    function whose(windowClass: string, among: var): var {
        const id = root.idOf(windowClass);
        const own = among.find(s => s.program === id) ?? among.find(s => s.anyWindow);
        const onlyOneAwaited = among.length === 1 ? among[0] : null;
        return own ?? (id === "" ? onlyOneAwaited : null);
    }

    function windowCame(windowClass: string): void {
        root.whose(windowClass, root.all)?.end();
    }

    Connections {
        target: root.all.length > 0 ? Hyprland : null

        function onRawEvent(event: HyprlandEvent): void {
            if (event.name === "openwindow")
                root.windowCame(String(event.data).split(",")[2] ?? "");
        }
    }

    Component {
        id: start

        Process {
            id: proc

            required property string program
            required property string name
            required property string screen
            required property bool anyWindow
            required property var again
            required property var openly
            property bool slow: false

            function end(): void {
                root.all = root.all.filter(s => s !== proc);
                if (proc.running)
                    proc.running = false;
                else
                    proc.destroy();
            }

            function ended(code: int): void {
                if (!root.all.includes(proc)) {
                    proc.destroy();
                    return;
                }
                const open = root.hasWindow(proc.program);
                const stoppedByUser = code > 128 && [2, 9, 15].includes(code - 128);
                if (code === 0 && !open) {
                    limit.interval = root.afterHandover;
                    limit.restart();
                    return;
                }
                if (code !== 0 && !open && !stoppedByUser)
                    root.failed(proc.name, proc.again, proc.openly);
                proc.end();
            }

            running: true
            onExited: code => Qt.callLater(proc.ended, code)

            readonly property Timer delay: Timer {
                interval: root.quick
                running: true
                onTriggered: proc.slow = true
            }

            readonly property Timer patience: Timer {
                id: limit

                interval: root.longest
                running: true
                onTriggered: proc.end()
            }
        }
    }
}
