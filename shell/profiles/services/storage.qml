// SPDX-License-Identifier: GPL-3.0-or-later
// What takes the space, and cleaning what the user ticked (storage.py). Only when a page asks.
import QtQuick
import Quickshell
import Caelestia.I18n

Scope {
    id: root

    property real total: 0
    property real free: 0
    // [{ kind, size, path }], largest first. kind: documents, pictures, music, videos, downloads, desktop, temporary, bin, apps, other
    property var parts: []
    readonly property bool measuring: usage.busy
    // { items: [{ id, size, safe }], bin, binSize, binToken, packages, canClean }
    property var temporary: null
    readonly property bool cleaning: helper.running === "clean" || helper.running === "clean-packages" || helper.running === "empty-bin"
    property string error: ""
    property real freed: 0

    function measure(): void {
        if (usage.busy)
            return;
        root.parts = [];
        usage.call(["usage"], root.complain, said => {
            if (said.total !== undefined) {
                root.total = said.total;
                root.free = said.free;
            } else if (said.kind) {
                root.parts = [...root.parts, said].sort((a, b) => b.size - a.size);
            }
        });
    }

    function complain(said: var): void {
        root.error = said.error || root.error;
    }

    // The page was closed
    function rest(): void {
        usage.stop();
    }

    function look(): void {
        root.error = "";
        root.read();
    }

    function read(): void {
        helper.call(["temporary"], said => {
            root.complain(said);
            if (said.ok)
                root.temporary = said;
        }, null);
    }

    function clean(ids: var): void {
        root.error = "";
        helper.call(["clean", ...ids], said => {
            root.error = said.error ? `${Tr.tr("Not everything could be removed")}: ${said.error}` : "";
            root.freed = said.freed ?? 0;
            root.read();
        }, null);
    }

    function emptyBin(): void {
        root.error = "";
        helper.call(["empty-bin", root.temporary?.binToken ?? ""], said => {
            root.error = said.error ?? "";
            root.read();
        }, null);
    }

    // The system's own tool; the password is asked by the desktop's prompt
    function cleanPackages(): void {
        root.error = "";
        helper.call(["clean-packages"], said => {
            root.error = said.error ?? "";
            root.read();
        }, null);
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
