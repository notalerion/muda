//@ pragma AppId muda-task-manager
//@ pragma ShellId muda-task-manager
// SPDX-License-Identifier: GPL-3.0-or-later
// The task manager is a program of its own: it works when the shell hangs, and closing its
// window ends it. Started by ./open. Each style draws its own window in <style>/Main.qml.
import QtQuick
import Quickshell
import Quickshell.Io
import qs.windows as Windows
import qs.nothing as Nothing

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
        const styles = ["windows", "nothing"];
        root.look = state.look ?? { mode: "dark", accent: "" };
        // A style of the user's own looks like the one it is made from
        root.style = styles.find(s => s === state.name) ?? styles.find(s => s === state.fallback) ?? "windows";
        root.styles = state.name && state.name !== root.style ? [root.style, state.name] : [root.style];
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
        implicitWidth: Math.min(940, (screen?.width ?? 1920) - 80)
        implicitHeight: Math.min(660, (screen?.height ?? 1080) - 120)
        minimumSize: Qt.size(480, 360)
        onClosed: Qt.quit()

        Loader {
            id: loader

            anchors.fill: parent
            active: root.style !== ""
            sourceComponent: root.style === "nothing" ? nothingLook : windowsLook
            onLoaded: (item as Item).forceActiveFocus()
        }

        Component {
            id: windowsLook

            Windows.Main {
                monitor: numbers
                win: window
                dark: root.look.mode !== "light"
                accent: root.look.accent || ""
                clear: root.look.blur === true ? Math.max(0, Math.min(90, Number(root.look.clear) || 0)) / 100 : 0
            }
        }

        Component {
            id: nothingLook

            Nothing.Main {
                monitor: numbers
                win: window
                dark: root.look.mode !== "light"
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
            return JSON.stringify({ style: root.style, mode: root.look.mode, page: numbers.page, rows: numbers.rows.length,
                apps: numbers.tasks.filter(t => t.kind === "app").map(t => numbers.nameOf(t)), devices: numbers.devices.map(d => d.title),
                startup: numbers.startup.map(s => [s.id, s.on]), services: numbers.services.length, asking: numbers.asking !== null, filter: numbers.filter });
        }
    }
}
