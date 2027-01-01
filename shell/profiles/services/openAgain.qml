// SPDX-License-Identifier: GPL-3.0-or-later
// Programs that open again after signing in, and sets: programs, desktops, style and quiet by one
// click. openagain.py looks at the windows and starts programs, hypr/hyprland/reopen.lua places them.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Caelestia.I18n
import qs.pieces
import qs.services
import qs.utils

Scope {
    id: root

    property var system: null
    property var notifications: null
    property var apps: null
    // Changes the style; only the shell can
    property var switchStyle: null
    property string style: ""

    // off, ask or always
    readonly property string mode: root.stored.mode ?? "off"
    // [{ name, windows, style, dnd, gameMode }]
    readonly property var sets: root.stored.sets ?? []
    readonly property alias stored: kept.stored

    // What was open when the computer was left; empty once answered
    property var before: []
    property bool asking: false
    property string error: ""

    readonly property string folder: Paths.kept
    readonly property string list: `${root.folder}/open-again.json`
    // One start of Hyprland is asked once, however often the shell starts
    readonly property string session: String(Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE") ?? "")
    property bool ready: false

    function save(part: var): void {
        kept.change(part);
    }

    function setMode(mode: string): void {
        root.save({ mode });
        if (mode === "off")
            Quickshell.execDetached(["rm", "-f", root.list]);
        else
            quiet.restart();
    }

    function programsOf(windows: var): string {
        const nameOf = id => {
            const name = root.apps?.identity(id).name ?? id;
            return name === id ? id.split(".").pop() : name;
        };
        return [...new Set(windows.map(w => nameOf(w.app || w.class)))].join(", ");
    }

    function troubleOf(said: var): string {
        if (!said.ok)
            return Tr.tr("The programs could not be opened");
        return [
            said.failed.length > 0 ? Tr.tr("Not installed any more: %1").arg(root.programsOf(said.failed)) : "",
            said.moved ? Tr.tr("A screen is not there, its programs are on another one") : ""
        ].filter(t => t !== "").join(". ");
    }

    // how: "--take" moves what is open already, "--one" is a single window closed a moment ago, "" after signing in
    function open(windows: var, how: string, done = null): void {
        root.error = "";
        helper.call(["open", ...(how === "" ? [] : [how])], said => {
            root.error = root.troubleOf(said);
            done?.();
        }, null, JSON.stringify(windows) + "\n");
    }

    // The answer to the question after signing in
    function answer(yes: bool): void {
        root.asking = false;
        if (yes)
            root.open(root.before, "");
        root.before = [];
        quiet.restart();
    }

    // A set of what is open now; the same name is written over
    function keepSet(name: string): void {
        const wanted = name.trim().slice(0, 40);
        if (wanted === "" || helper.running === "look")
            return;
        helper.call(["look"], said => {
            root.error = said.ok ? "" : Tr.tr("The open windows could not be read");
            if (said.ok)
                root.save({ sets: [...root.sets.filter(s => s.name !== wanted), { name: wanted, windows: said.windows, style: root.style, dnd: false, gameMode: false }] });
        }, null);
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
        root.notifications?.setDndByHand(Boolean(set.dnd));
        if (root.system && Boolean(set.gameMode) !== root.system.gameMode)
            root.system.toggleGameMode();
        root.open(set.windows, "--take");
    }

    readonly property bool ending: Leaving.state !== ""

    onEndingChanged: {
        if (!root.ending)
            quiet.restart();
    }

    Binding {
        target: Leaving
        property: "keepIn"
        value: root.ready && root.mode !== "off" && !root.asking ? root.list : ""
    }

    HelperProcess {
        id: helper

        script: "openagain.py"
    }

    // Ten seconds after the last change. At the end of a session windows close faster than that,
    // so the list of before stays
    Timer {
        id: quiet

        interval: 10000
        onTriggered: {
            if (root.ready && root.mode !== "off" && !root.asking && !root.ending)
                helper.call(["keep", root.list], null, null);
        }
    }

    Connections {
        target: root.mode === "off" ? null : Hyprland

        function onRawEvent(event: HyprlandEvent): void {
            if (/^(openwindow|closewindow|movewindow|changefloatingmode|fullscreen|activewindow)$/.test(event.name))
                quiet.restart();
        }
    }

    Kept {
        id: kept

        name: "open-again-settings"
        onRead: {
            if (root.ready)
                return;
            if (root.mode !== "off" && root.stored.session !== root.session)
                last.reload();
            else
                root.ready = true;
        }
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
            root.before = Json.read(text(), {}, root.list).windows ?? [];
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
