// SPDX-License-Identifier: GPL-3.0-or-later
// The first start (shell/modules/firststart). It only keeps where the user is and which programs
// are wanted: each question is answered through the service of its own settings page, at once.
// Same file in shell/profiles/services and prototype/profiles/services.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io

Scope {
    id: root

    property var tr: text => text
    property bool open: false
    property bool read: false
    // { version, wanted, done, step, answered }. wanted: by `muda install` on a new computer, or by the image.
    // answered: the pages the installer has asked already, by id; they are left out this one time
    property var stored: ({})

    readonly property string folder: `${String(Quickshell.env("MUDA_MODULES_ROOT") || "") || Quickshell.shellPath("../modules")}/first-start`

    // [{ id, name, icon, programs: [{ package, name, about, installed }] }]
    property var groups: []
    property bool asked: false
    property var chosen: []
    property bool installing: false
    property string progress: ""
    property string error: ""
    property bool installed: false

    function show(): void {
        root.open = true;
    }

    function save(part: var): void {
        root.stored = Object.assign({ version: 1 }, root.stored, part);
        file.setText(JSON.stringify(root.stored, null, 2));
    }

    // Closed on the way: it does not come back by itself
    function finish(): void {
        root.open = false;
        root.save({ wanted: false, done: true, step: "", answered: undefined });
    }

    function loadPrograms(): void {
        if (root.asked)
            return;
        root.asked = true;
        lister.running = true;
    }

    function choose(name: string, on: bool): void {
        root.installed = false;
        root.chosen = on ? [...root.chosen.filter(p => p !== name), name] : root.chosen.filter(p => p !== name);
    }

    function install(): void {
        if (root.installing || root.chosen.length === 0)
            return;
        root.error = root.progress = "";
        root.installing = true;
        installer.command = ["python3", `${root.folder}/programs.py`, "install", ...root.chosen];
        installer.running = true;
    }

    Process {
        id: lister

        command: ["python3", `${root.folder}/programs.py`, "list"]
        stdout: SplitParser {
            onRead: line => {
                const said = JSON.parse(line);
                const groups = said.groups ?? [];
                if (root.groups.length === 0)
                    root.chosen = [].concat(...groups.map(g => g.programs.filter(p => p.preset && !p.installed).map(p => p.package)));
                root.groups = groups;
            }
        }
    }

    Process {
        id: installer

        property var last: ({})

        stdout: SplitParser {
            onRead: line => {
                installer.last = JSON.parse(line);
                if (installer.last.line)
                    root.progress = installer.last.line;
            }
        }
        onExited: { // qmllint disable signal-handler-parameters
            root.installing = false;
            root.installed = installer.last.ok === true;
            root.error = root.installed ? "" : root.tr(installer.last.error || "The programs could not be installed");
            if (root.installed)
                root.chosen = [];
            else if (!root.open)
                Quickshell.execDetached(["notify-send", "-a", root.tr("Programs"), "-i", "dialog-error", "--", root.tr("The programs could not be installed"), root.error.replace(/&/g, "&amp;").replace(/</g, "&lt;")]);
            lister.running = true;
        }
    }

    FileView {
        id: file

        path: `${Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state"}/muda/first-start.json`
        atomicWrites: true
        printErrors: false
        onLoaded: {
            try {
                const read = JSON.parse(text());
                if (read && typeof read === "object")
                    root.stored = read;
            } catch (e) {}
            if (root.stored.wanted === true)
                root.open = true;
            root.read = true;
        }
        onLoadFailed: root.read = true
    }

    IpcHandler {
        target: "firstStart"

        function open(): void {
            root.show();
        }
    }
}
