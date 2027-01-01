// SPDX-License-Identifier: GPL-3.0-or-later
// The colours, letters and icons of the programs (GTK, Qt), one run of themes/apply.py after the other. Of several
// that wait only the last one counts
// From: ProfileHost.qml
import QtQuick
import Quickshell
import Caelestia.Scheme
import qs.services
import "services"

Scope {
    id: root

    required property ProfileFiles files
    readonly property bool waiting: runner.queue.length > 0

    signal dressed

    function wear(args: var): void {
        root.start(args, null);
    }

    function giveBack(options: list<string>): void {
        root.start(["default", ...options], () => Colours.setScheme(Colours.scheme, Colours.flavour, true));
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

    function start(args: var, done: var): void {
        const script = root.script();
        if (script === "")
            return;
        runner.call([script, "apply", ...args], said => {
            if (said.ok)
                done?.();
            else
                console.warn(`[profiles] themes/apply.py: ${said.error}`);
            if (runner.queue.length === 0)
                root.dressed();
        });
    }

    function script(): string {
        const shipped = [Quickshell.shellPath("../themes/apply.py"), Quickshell.shellPath("themes/apply.py")];
        return String(Quickshell.env("MUDA_THEMES_SCRIPT") || "").trim() || shipped.find(p => root.files.read(p).ok) || "";
    }

    HelperProcess {
        id: runner

        script: "python3"
        text: true
        latest: true
        repeats: true
    }
}
