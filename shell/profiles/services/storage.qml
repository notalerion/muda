// SPDX-License-Identifier: GPL-3.0-or-later
// What takes the space, and cleaning what the user ticked (storage.py). Only when a page asks.
// Same file in shell/profiles/services and prototype/profiles/services.
import QtQuick
import Quickshell

Scope {
    id: root

    // How the shell opens a terminal: arguments of the program inside
    property var terminal: args => Quickshell.execDetached(["xterm", ...args])

    property real total: 0
    property real free: 0
    // [{ kind, size, path }], largest first. kind: documents, pictures, music, videos, downloads, desktop, temporary, bin, apps, other
    property var parts: []
    readonly property bool measuring: usage.busy
    // { items: [{ id, size, safe }], bin, binSize, binToken, packages, canClean }
    property var temporary: null
    readonly property bool cleaning: helper.running === "clean" || helper.running === "empty-bin"
    property string error: ""
    property real freed: 0

    function measure(): void {
        if (usage.busy)
            return;
        root.parts = [];
        usage.call(["usage"], null, said => {
            if (said.total !== undefined) {
                root.total = said.total;
                root.free = said.free;
            } else if (said.kind) {
                root.parts = [...root.parts, said].sort((a, b) => b.size - a.size);
            }
        });
    }

    // The page was closed
    function rest(): void {
        usage.stop();
    }

    function look(): void {
        helper.call(["temporary"], said => {
            if (said.ok)
                root.temporary = said;
        }, null);
    }

    function clean(ids: var): void {
        root.error = "";
        helper.call(["clean", ...ids], said => {
            root.error = said.error ?? "";
            root.freed = said.freed ?? 0;
            root.look();
        }, null);
    }

    function emptyBin(): void {
        root.error = "";
        helper.call(["empty-bin", root.temporary?.binToken ?? ""], said => {
            root.error = said.error ?? "";
            root.look();
        }, null);
    }

    // The system's own tool, in a terminal: it shows what it does and asks for the password
    function cleanPackages(): void {
        root.terminal(["-e", "sh", "-c", "sudo paccache -r; read -r _"]);
    }

    function size(bytes: real): string {
        const step = [[1099511627776, "TB"], [1073741824, "GB"], [1048576, "MB"], [1024, "KB"]].find(s => bytes >= s[0]) ?? [1, "B"];
        const n = bytes / step[0];
        return `${n >= 100 || step[0] === 1 ? Math.round(n) : n.toPrecision(3)} ${step[1]}`;
    }

    HelperProcess {
        id: helper

        script: "storage.py"
    }

    HelperProcess {
        id: usage

        script: "storage.py"
    }
}
