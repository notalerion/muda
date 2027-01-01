// SPDX-License-Identifier: GPL-3.0-or-later
// Which windows a sound comes from, by the numbers of the processes: a browser plays from a child of the process that has its windows.
// New: looked at unheard.qml, Leaving.qml and the volume of KDE's task manager, which also guesses by name; here unsure is no answer
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire
import qs.services

Scope {
    id: root

    property bool active: false

    readonly property var voices: [...programs.instances]
    readonly property string pidPairs: root.voices.length === 0 ? "" : Object.entries(Hypr.windowFacts).filter(([, fact]) => fact.ipc?.pid > 1).map(([address, fact]) => `${address}=${fact.ipc.pid}`).sort().join(" ")
    readonly property var windowsByPid: {
        const found = {};
        for (const pair of root.pidPairs.split(" ").filter(Boolean)) {
            const [address, pid] = pair.split("=");
            found[pid] = [...(found[pid] ?? []), address];
        }
        return found;
    }
    readonly property string windowPids: !root.voices.some(v => v.enclosed) ? "" : Object.keys(root.windowsByPid).join(" ")
    property var windowProcesses: ({})

    onWindowPidsChanged: root.windowProcesses = root.windowPids.split(" ").filter(Boolean).reduce((all, pid) => Object.assign(all, { [pid]: root.windowProcesses[pid] ?? root.processOf(pid) }), {})

    // "": nothing plays, "on", "muted"
    function stateOf(windows: var): string {
        const all = root.voicesOf(windows);
        return all.some(v => v.plays && !v.muted) ? "on" : all.some(v => v.muted) ? "muted" : "";
    }

    function toggle(windows: var): void {
        const mute = root.stateOf(windows) === "on";
        root.voicesOf(windows).forEach(v => Audio.setStreamMuted(v.modelData, mute));
    }

    function voicesOf(windows: var): var {
        return root.voices.filter(v => windows.some(w => v.windows.includes(w.address)));
    }

    function processOf(pid: var): var {
        status.path = `/proc/${pid}/status`;
        const said = status.text();
        status.path = "";
        const field = name => new RegExp(`^${name}:\\s*(.*)$`, "m").exec(said)?.[1] ?? "";
        return {
            name: field("Name"),
            parent: Number(field("PPid")),
            enclosed: field("NSpid").trim().split(/\s+/).length > 1
        };
    }

    // The kernel keeps 15 letters of a name
    function isNamed(process: var, binary: string): bool {
        return binary !== "" && process.name === binary.slice(0, 15);
    }

    // A sandbox counts its processes anew, so there the name has to do, when only one program in a sandbox has it
    function windowsOfEnclosed(binary: string): var {
        const same = Object.entries(root.windowProcesses).filter(([, process]) => process.enclosed && root.isNamed(process, binary));
        return same.length === 1 ? root.windowsByPid[same[0][0]] ?? [] : [];
    }

    component Voice: QtObject {
        id: voice

        required property PwNode modelData
        readonly property bool ready: voice.modelData?.ready ?? false
        readonly property bool muted: voice.modelData?.audio?.muted ?? false
        readonly property bool plays: voice.ready && voice.modelData.properties["pulse.corked"] !== "true"
        property string binary: ""
        property var family: []
        property bool enclosed: false
        readonly property var windows: root.windowsByPid[voice.family.find(pid => root.windowsByPid[pid])]
            ?? (voice.enclosed ? root.windowsOfEnclosed(voice.binary) : [])

        function trace(): void {
            if (!voice.ready)
                return;
            const told = voice.modelData.properties;
            const pid = Number(told["application.process.id"] ?? 0);
            const binary = String(told["application.process.binary"] ?? "");
            if (!(pid > 0) || pid === Quickshell.processId)
                return;
            const family = [pid];
            let process = root.processOf(pid);
            const isHere = root.isNamed(process, binary);
            while (root.isNamed(process, binary)) {
                family.push(process.parent);
                process = root.processOf(process.parent);
            }
            voice.binary = binary;
            voice.family = isHere ? family.slice(0, -1) : family;
            voice.enclosed = !isHere;
        }

        onReadyChanged: voice.trace()
        Component.onCompleted: voice.trace()
    }

    Variants {
        id: programs

        model: root.active ? Audio.streams.filter(n => n.type === PwNodeType.AudioOutStream) : []

        Voice {}
    }

    FileView {
        id: status

        blockLoading: true
        blockAllReads: true
        printErrors: false
    }
}
