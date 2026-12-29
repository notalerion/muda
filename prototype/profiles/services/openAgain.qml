// SPDX-License-Identifier: GPL-3.0-or-later
// Programs that open again after signing in, and sets: programs, desktops, style and quiet by one
// click. openagain.py looks at the windows and starts programs, hypr/hyprland/reopen.lua places them.
// Same file in shell/profiles/services and prototype/profiles/services.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

Scope {
    id: root

    property var system: null
    property var notifications: null
    // Changes the style; only the shell can
    property var switchStyle: null
    property string style: ""
    property var tr: text => text

    // off, ask or always
    readonly property string mode: root.stored.mode ?? "off"
    // Classes that never open again
    readonly property var skipped: root.stored.skipped ?? []
    // [{ name, windows, style, dnd, gameMode }]
    readonly property var sets: root.stored.sets ?? []
    property var stored: ({})

    // What was open when the computer was left; empty once answered
    property var before: []
    property bool asking: false
    property bool busy: false
    property string error: ""

    readonly property string script: Qt.resolvedUrl("openagain.py").toString().replace(/^file:\/\//, "")
    readonly property string folder: `${Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state"}/muda`
    readonly property string list: `${root.folder}/open-again.json`
    // One start of Hyprland is asked once, however often the shell starts
    readonly property string session: String(Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE") ?? "")
    property bool ready: false

    function save(part: var): void {
        root.stored = Object.assign({ version: 1 }, root.stored, part);
        file.setText(JSON.stringify(root.stored, null, 2));
    }

    function setMode(mode: string): void {
        root.save({ mode });
        if (mode === "off")
            Quickshell.execDetached(["rm", "-f", root.list]);
        else
            quiet.restart();
    }

    function skip(kind: string, on: bool): void {
        root.save({ skipped: on ? [...root.skipped.filter(k => k !== kind), kind] : root.skipped.filter(k => k !== kind) });
    }

    function open(windows: var, take: bool): void {
        root.error = "";
        opener.command = ["python3", root.script, "open", ...(take ? ["--take"] : [])];
        opener.text = JSON.stringify(windows) + "\n";
        opener.running = true;
    }

    // The answer to the question after signing in
    function answer(yes: bool): void {
        root.asking = false;
        if (yes)
            root.open(root.before.filter(w => !root.skipped.includes(w.class)), false);
        root.before = [];
        quiet.restart();
    }

    // A set of what is open now; the same name is written over
    function keepSet(name: string): void {
        const wanted = name.trim().slice(0, 40);
        if (wanted === "" || looker.running)
            return;
        looker.name = wanted;
        looker.running = true;
    }

    function removeSet(name: string): void {
        root.save({ sets: root.sets.filter(s => s.name !== name) });
    }

    function changeSet(name: string, part: var): void {
        root.save({ sets: root.sets.map(s => s.name === name ? Object.assign({}, s, part) : s) });
    }

    function startSet(name: string): void {
        const set = root.sets.find(s => s.name === name);
        if (!set)
            return;
        if (set.style && set.style !== root.style)
            root.switchStyle?.(set.style);
        if (root.notifications && Boolean(set.dnd) !== root.notifications.dnd)
            root.notifications.toggleDnd();
        if (root.system && Boolean(set.gameMode) !== root.system.gameMode)
            root.system.toggleGameMode();
        root.open(set.windows, true);
    }

    Process {
        id: looker

        property string name: ""

        command: ["python3", root.script, "look"]
        stdout: StdioCollector {
            onStreamFinished: {
                let said = {};
                try {
                    said = JSON.parse(text);
                } catch (e) {}
                root.error = said.ok ? "" : root.tr("The open windows could not be read");
                if (said.ok)
                    root.save({ sets: [...root.sets.filter(s => s.name !== looker.name), { name: looker.name, windows: said.windows, style: root.style, dnd: false, gameMode: false }] });
            }
        }
    }

    Process {
        id: opener

        property string text: ""

        stdinEnabled: true
        onStarted: opener.write(opener.text)
        stdout: StdioCollector {
            onStreamFinished: {
                let said = {};
                try {
                    said = JSON.parse(text);
                } catch (e) {}
                root.error = !said.ok ? root.tr("The programs could not be opened") : said.failed.length > 0 ? root.tr("Not installed any more: %1").arg(said.failed.join(", ")) : "";
            }
        }
    }

    Process {
        id: keeper

        command: ["python3", root.script, "keep", root.list]
    }

    // Ten seconds after the last change. At the end of a session windows close faster than that,
    // so the list of before stays
    Timer {
        id: quiet

        interval: 10000
        onTriggered: {
            if (root.ready && root.mode !== "off" && !root.asking && !keeper.running)
                keeper.running = true;
        }
    }

    Connections {
        target: root.mode === "off" ? null : Hyprland

        function onRawEvent(event: HyprlandEvent): void {
            if (/^(openwindow|closewindow|movewindow|changefloatingmode|fullscreen|activewindow)$/.test(event.name))
                quiet.restart();
        }
    }

    FileView {
        id: file

        path: `${root.folder}/open-again-settings.json`
        atomicWrites: true
        printErrors: false
        onLoaded: {
            try {
                const read = JSON.parse(text());
                if (read && typeof read === "object")
                    root.stored = read;
            } catch (e) {}
            if (root.mode !== "off" && root.stored.session !== root.session)
                last.reload();
            else
                root.ready = true;
        }
        onLoadFailed: root.ready = true
    }

    FileView {
        id: last

        path: root.mode === "off" ? "" : root.list
        printErrors: false
        onLoadFailed: root.ready = true
        onLoaded: {
            if (root.ready)
                return;
            root.ready = true;
            try {
                root.before = JSON.parse(text()).windows ?? [];
            } catch (e) {}
            root.save({ session: root.session });
            if (root.before.length === 0)
                return;
            if (root.mode === "always")
                root.answer(true);
            else
                root.asking = true;
        }
    }

    IpcHandler {
        target: "sets"

        function start(name: string): void {
            root.startSet(name);
        }
    }
}
