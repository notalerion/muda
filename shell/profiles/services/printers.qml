// SPDX-License-Identifier: GPL-3.0-or-later
// Printers of CUPS (printers.py). Asks only while a page holds it with watch(true).
import QtQuick
import Quickshell

Scope {
    id: root

    // "" not asked yet, "missing" (CUPS is not installed), "off" (it does not run) or "on"
    property string state: ""
    // [{ name, title, where, status: ready | printing | stopped, reason, default, jobs: [{ id, user, size, when }] }]
    property var printers: []
    // [{ name, uri }] around here, not set up yet
    property var found: []
    readonly property bool finding: helper.running === "find"
    readonly property bool busy: helper.busy && !["", "list", "find"].includes(helper.running)
    property string error: ""
    property int watchers: 0

    function watch(on: bool): void {
        root.watchers = Math.max(0, root.watchers + (on ? 1 : -1));
        if (on)
            root.refresh();
    }

    function refresh(): void {
        helper.call(["list"], said => {
            if (!said.ok) {
                root.error = said.error;
                return;
            }
            root.state = said.state;
            if (JSON.stringify(said.printers) !== JSON.stringify(root.printers))
                root.printers = said.printers;
        }, null);
    }

    function find(): void {
        root.found = [];
        helper.call(["find"], said => {
            root.error = said.ok ? "" : said.error;
            root.found = said.found ?? [];
        }, null);
    }

    function change(args: var): void {
        root.error = "";
        helper.call(args, said => {
            root.error = said.ok ? "" : said.error;
            root.refresh();
        }, null);
    }

    // uri: an address such as 192.168.1.20 is enough
    function add(name: string, uri: string): void {
        root.change(["add", name, uri]);
    }

    function remove(name: string): void {
        root.change(["remove", name]);
    }

    function setDefault(name: string): void {
        root.change(["default", name]);
    }

    function cancel(job: string): void {
        root.change(["cancel", job]);
    }

    function testPage(name: string): void {
        root.change(["test", name]);
    }

    HelperProcess {
        id: helper

        script: "printers.py"
    }

    // CUPS tells nobody about its queue without a service of ours: look while the page is open
    Timer {
        interval: 4000
        repeat: true
        running: root.watchers > 0 && root.state === "on"
        onTriggered: root.refresh()
    }
}
