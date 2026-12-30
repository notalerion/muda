// SPDX-License-Identifier: GPL-3.0-or-later
// Errors and numbers of the desktop, kept on this computer only. modules/diagnostics/diagnostics.py does the work: one short
// run every five minutes; this has the clock, and the words and lines for the pages.
// Same file in shell/profiles/services and prototype/profiles/services.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io

Scope {
    id: root

    property var tr: text => text
    property string style: ""
    // Only the real shell writes things down
    property bool collects: false

    readonly property string folder: `${String(Quickshell.env("MUDA_MODULES_ROOT") || "") || Quickshell.shellPath("../modules")}/diagnostics`
    // False when the module is not there
    property bool available: true
    property bool on: true

    // [{ id, k, what, where, detail, n, first, last, versions }], the newest first
    property var errors: []
    // Memory and processor of shell and Hyprland together: [[MB, %] or null], from old to new
    property var day: []
    property var week: []
    property string span: "day"
    readonly property var values: root.span === "week" ? root.week : root.day
    // The last sample, and the seconds the last start took
    property var now: null
    property var ready: null

    property bool failed: false
    property string message: ""
    // The last report
    property string file: ""

    function call(args: var, done: var): void {
        helper.call(args, said => {
            root.failed = !said.ok;
            root.message = said.ok ? "" : root.tr("That did not work: %1").arg(said.error ?? "");
            if (said.ok)
                done(said);
        }, null);
    }

    function load(): void {
        helper.call(["read"], said => {
            root.available = said.ok;
            if (!said.ok)
                return;
            root.on = said.on;
            root.errors = said.errors;
            root.day = said.day;
            root.week = said.week;
            root.now = said.now;
            root.ready = said.ready;
        }, null);
    }

    function setOn(on: bool): void {
        root.call(["switch", on ? "on" : "off"], said => root.on = said.on);
    }

    function clear(): void {
        root.call(["clear"], () => root.load());
    }

    function report(): void {
        root.call(["report"], said => {
            root.file = said.path;
            root.message = root.tr("Saved in Documents: %1").arg(said.path.split("/").pop());
        });
    }

    function showReport(): void {
        Quickshell.execDetached([`${root.folder}/../files/open`, root.file]);
    }

    // --- Words ---

    function title(error: var): string {
        if (error.k === "crash")
            return root.tr("%1 crashed").arg(error.what);
        if (error.k === "safe")
            return root.tr("Started in safe mode %1").arg(error.what);
        if (error.k === "gpu")
            return root.tr("Graphics card: %1").arg(error.what);
        if (error.k === "module")
            return root.tr("Module %1 does not work").arg(error.what);
        return error.what;
    }

    function when(seconds: real): string {
        return Qt.formatDateTime(new Date(seconds * 1000), "d MMM yyyy, hh:mm");
    }

    function often(error: var): string {
        return error.n === 1 ? root.tr("Once") : root.tr("%1 times").arg(error.n);
    }

    // [{ title, text }]: what opens on a click
    function details(error: var): var {
        return [
            { title: root.tr("What"), text: root.title(error) },
            { title: root.tr("Where"), text: error.where },
            { title: root.tr("Details"), text: error.detail },
            { title: root.tr("First time"), text: root.when(error.first) },
            { title: root.tr("Last time"), text: root.when(error.last) },
            { title: root.tr("Version"), text: error.versions.join(", ") }
        ].filter(d => d.text !== "");
    }

    readonly property string nowText: {
        const part = (name, use) => use ? `${name} ${use.mem === null ? "" : root.amount(0, use.mem) + ", "}${root.amount(1, use.cpu)}` : "";
        const all = root.now ? [part(root.tr("Shell"), root.now.shell), part("Hyprland", root.now.hyprland)] : [];
        if (root.ready !== null)
            all.push(root.tr("ready after %1 s").arg(root.ready));
        return all.filter(t => t !== "").join("  ·  ");
    }

    // --- Lines. which: 0 memory, 1 processor ---

    function amount(which: int, value: real): string {
        return which === 0 ? `${Math.round(value)} MB` : `${value.toFixed(1)} %`;
    }

    // The top of the picture: a quarter above the highest value
    function top(which: int): real {
        return Math.max(1, ...root.values.filter(v => v).map(v => v[which])) * 1.25;
    }

    // One line for each time without a break; where the computer was off there is none
    function lines(which: int, width: real, height: real): var {
        const step = width / Math.max(1, root.values.length), top = root.top(which), out = [];
        let line = null;
        root.values.forEach((v, i) => {
            if (!v) {
                line = null;
                return;
            }
            const y = height - 1 - v[which] / top * (height - 2);
            if (!line)
                out.push(line = [Qt.point(i * step, y)]);
            line.push(Qt.point((i + 1) * step, y));
        });
        return out;
    }

    // What the pointer is on, 0 to 1; without a pointer (-1) the average
    function reading(which: int, at: real): string {
        const known = root.values.filter(v => v);
        if (known.length === 0)
            return root.tr("Nothing yet");
        if (at < 0)
            return root.tr("%1 on average").arg(root.amount(which, known.reduce((sum, v) => sum + v[which], 0) / known.length));
        const index = Math.min(root.values.length - 1, Math.floor(at * root.values.length)), value = root.values[index];
        const length = root.span === "week" ? 604800 : 86400;
        const time = Qt.formatDateTime(new Date(Date.now() - length * 1000 * (1 - index / root.values.length)), root.span === "week" ? "ddd hh:mm" : "hh:mm");
        return `${time}  ${value ? root.amount(which, value[which]) : root.tr("off")}`;
    }

    HelperProcess {
        id: helper

        script: `file://${root.folder}/diagnostics.py`
    }

    FileView {
        path: `${String(Quickshell.env("MUDA_USER_DIR") || "") || `${String(Quickshell.env("XDG_CONFIG_HOME") || "") || `${Quickshell.env("HOME")}/.config`}/muda`}/diagnostics.json`
        printErrors: false
        onLoaded: {
            try {
                root.on = JSON.parse(text()).on !== false;
            } catch (e) {}
        }
    }

    // The only clock. The first run comes a minute after the start, when that is over
    Timer {
        property bool first: true

        running: root.collects && root.on && root.available
        repeat: true
        interval: first ? 60000 : 300000
        onTriggered: {
            first = false;
            helper.call(["sample", root.style], null, null);
        }
    }
}
