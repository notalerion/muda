//@ pragma AppId muda-task-manager
//@ pragma ShellId muda-task-manager
// SPDX-License-Identifier: GPL-3.0-or-later
// The task manager is a program of its own: it works when the shell hangs, and closing its
// window ends it. Started by ./open. Each style draws its own window in <style>/Main.qml,
// loaded on demand so the unused style is never parsed or compiled.
import QtQuick
import Quickshell
import Quickshell.Io
// Not used by name: Quickshell only knows the files of folders it finds in an import
import "windows" as Windows
import "nothing" as Nothing
import "default" as Default
import "default/parts" as Parts

ShellRoot {
    id: root

    property var look: ({ mode: "dark", accent: "" })
    property string style: ""
    property list<string> styles: []

    // hypr/hyprland/profiles.lua keeps the style in use here
    function readState() {
        let state = {};
        try {
            state = JSON.parse(stateFile.text());
        } catch (e) {}
        const known = ["windows", "nothing"];
        root.look = state.look ?? { mode: "dark", accent: "" };
        // A style of the user's own looks like the one it is made from
        root.style = known.find(s => s === state.name) ?? known.find(s => s === state.fallback) ?? "default";
        root.styles = state.name && state.name !== root.style ? [root.style, state.name] : [root.style];
        loader.sync();
    }

    FileView {
        id: stateFile

        path: Quickshell.env("MUDA_HYPR_PROFILE_STATE") || `${Quickshell.env("XDG_RUNTIME_DIR")}/hypr/${Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE")}/muda-profile.json`
        blockLoading: true
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: root.readState()
        onLoadFailed: root.readState()
    }

    Monitor {
        id: numbers

        ownName: root.style === "nothing" ? tr("Monitor") : tr("Task Manager")
        styles: root.styles
        programIcon: root.style === "windows" ? Qt.resolvedUrl("windows/icons/program.svg") : ""
        awake: window.visible && !window.minimized
    }

    FloatingWindow {
        id: window

        title: numbers.ownName
        color: "transparent"
        fullscreen: loader.item?.whole ?? false
        implicitWidth: Math.min(940, (screen?.width ?? 1920) - 80)
        implicitHeight: Math.min(660, (screen?.height ?? 1080) - 120)
        minimumSize: Qt.size(480, 360)
        onClosed: Qt.quit()

        Loader {
            id: loader

            function sync(): void {
                if (!item)
                    return;
                item.monitor = numbers;
                item.win = window;
                item.dark = root.look.mode !== "light";
                if ("accent" in item)
                    item.accent = root.look.accent || "";
                if ("ramp" in item)
                    item.ramp = root.look.ramp ? root.look.ramp.split(" ") : [];
                if ("clear" in item)
                    item.clear = root.look.blur === true ? Math.max(0, Math.min(90, Number(root.look.clear) || 0)) / 100 : 0;
            }

            anchors.fill: parent
            source: root.style === "" ? "" : `${root.style}/Main.qml`
            onLoaded: {
                sync();
                (item as Item).forceActiveFocus();
            }
        }
    }

    IpcHandler {
        target: "taskManager"

        function page(name: string): void {
            numbers.page = name;
        }

        // For the test: what the window shows, without reading pixels
        function state(): string {
            const devs = numbers.devices.length ? numbers.devices : (numbers.machine?.full ? numbers.describe(numbers.machine) : []);
            return JSON.stringify({ style: root.style, mode: root.look.mode, page: numbers.page, rows: numbers.rows.length,
                apps: numbers.tasks.filter(t => t.kind === "app").map(t => numbers.nameOf(t)), devices: devs.map(d => d.title),
                startup: numbers.startup.map(s => [s.id, s.on]), services: numbers.services.length, asking: numbers.asking !== null, filter: numbers.filter });
        }
    }
}
