//@ pragma AppId muda-task-manager
//@ pragma ShellId muda-task-manager
// SPDX-License-Identifier: GPL-3.0-or-later
// The task manager is a program of its own: it works when the shell hangs, and closing its
// window ends it. Started by ./open. Each style draws its own window in <style>/Main.qml,
// loaded on demand so the unused style is never parsed or compiled. model: Monitor.qml, look: kit/Look.qml.
import QtQuick
import Quickshell
import Quickshell.Io
// Not used by name but for kit: Quickshell only knows the files of folders it finds in an import
import "kit"
import "windows" as Windows
import "nothing" as Nothing
import "default" as Default
import "default/parts" as Parts

ShellRoot {
    id: root

    readonly property string style: window.wears.face

    Monitor {
        id: numbers

        styles: window.wears.name === root.style ? [root.style] : [root.style, window.wears.name]
        awake: window.visible && !window.minimized
    }

    FaceWindow {
        id: window

        model: numbers
        faceOf: style => Qt.resolvedUrl(`${style}/Main.qml`)
        name: numbers.ownName
        titleShown: false
        room: Qt.size(940, 660)
        minimumSize: Qt.size(480, 360)
    }

    IpcHandler {
        target: "taskManager"

        function page(name: string): void {
            numbers.page = name;
        }

        // For the test: what the window shows, without reading pixels
        function state(): string {
            const devs = numbers.devices.length ? numbers.devices : (numbers.machine?.full ? numbers.describe(numbers.machine) : []);
            return JSON.stringify({ style: root.style, mode: window.wears.mode, page: numbers.page, rows: numbers.rows.length,
                apps: numbers.tasks.filter(t => t.kind === "app").map(t => numbers.nameOf(t)), devices: devs.map(d => d.title),
                startup: numbers.startup.map(s => [s.id, s.on]), services: numbers.services.length, asking: numbers.asking !== null, filter: numbers.filter });
        }
    }
}
