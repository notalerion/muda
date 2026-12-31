// SPDX-License-Identifier: GPL-3.0-or-later
// The colours, letters and icons of the programs (GTK, Qt), one run of themes/apply.py after the other. Of several
// that wait only the last one counts
// From: ProfileHost.qml
import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia.Scheme
import qs.services

Scope {
    id: root

    required property ProfileFiles files

    property var next: null
    property bool caelestiaTakesOver: false

    signal dressed

    function wear(args: var): void {
        root.start({ args: args, caelestiaTakesOver: false });
    }

    function giveBack(): void {
        root.start({ args: ["default"], caelestiaTakesOver: true });
    }

    function wearsStyle(): bool {
        const state = Quickshell.env("XDG_STATE_HOME") || `${Quickshell.env("HOME")}/.local/state`;
        try {
            const worn = JSON.parse(root.files.read(`${state}/muda/theme-state.json`).text).active;
            return typeof worn === "string" && !["", "default"].includes(worn);
        } catch (e) {
            return false;
        }
    }

    function start(theme: var): void {
        root.next = theme;
        if (!run.running)
            root.runNext();
    }

    function script(): string {
        const shipped = [Quickshell.shellPath("../themes/apply.py"), Quickshell.shellPath("themes/apply.py")];
        return String(Quickshell.env("MUDA_THEMES_SCRIPT") || "").trim() || shipped.find(p => root.files.read(p).ok) || "";
    }

    function runNext(): void {
        const theme = root.next;
        root.next = null;
        const script = theme ? root.script() : "";
        if (script === "")
            return;
        root.caelestiaTakesOver = theme.caelestiaTakesOver;
        run.command = ["python3", script, "apply", ...theme.args];
        run.running = true;
    }

    Process {
        id: run

        onExited: code => {
            if (code !== 0)
                console.warn(`[profiles] themes/apply.py exited with code ${code}`);
            else if (root.caelestiaTakesOver)
                Colours.setScheme(Colours.scheme, Colours.flavour, true);
            if (!root.next)
                root.dressed();
            root.runNext();
        }
    }
}
