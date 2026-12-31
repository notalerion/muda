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

    readonly property string style: look.face
    readonly property var given: ({ dark: look.dark, accent: look.userAccent, ramp: look.greys ? look.greys.split(" ") : [], clear: look.clear })
    onGivenChanged: loader.sync()

    Look {
        id: look
    }

    Monitor {
        id: numbers

        ownName: loader.item?.ownName || tr("Task Manager")
        styles: look.name === root.style ? [root.style] : [root.style, look.name]
        programIcon: loader.item?.programIcon ?? ""
        awake: window.visible && !window.minimized
    }

    Loader {
        source: "Fingers.qml"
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
                for (const key in root.given) {
                    if (key in item)
                        item[key] = root.given[key];
                }
            }

            anchors.fill: parent
            source: `${root.style}/Main.qml`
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
