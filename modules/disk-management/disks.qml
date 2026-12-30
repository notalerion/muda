//@ pragma UseQApplication
//@ pragma AppId muda-disk-management
//@ pragma ShellId muda-disk-management
// SPDX-License-Identifier: GPL-3.0-or-later
// Disk Management: the volumes above, the disks as bars below.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls.Basic
import Quickshell
import Quickshell.Io
import "kit"
import "nothing" as Nothing

ShellRoot {
    Frame {
        id: window

        property var disks: []
        property var tools: []
        property bool loaded: false
        property string failed: ""
        property string picked: ""
        property bool working: false

        readonly property var volumes: [].concat(...disks.map((d, i) => d.parts.filter(p => !p.free).map(p => Object.assign({ disk: i }, p))))
        readonly property var columns: [[tr("Volume"), 0.24], [tr("Layout"), 0.09], [tr("File System"), 0.13], [tr("Status"), 0.22], [tr("Capacity"), 0.11], [tr("Free Space"), 0.11], [tr("% Free"), 0.1]]
        readonly property color sheet: dark ? "#1f1f1f" : "#ffffff"
        readonly property color edge: dark ? "#3d3d3d" : "#d0d0d0"
        readonly property color primary: dark ? "#3a6ea5" : "#00007f"
        readonly property color empty: dark ? "#7a7a7a" : "#000000"

        function size(bytes: real): string {
            const step = [[1099511627776, "TB"], [1073741824, "GB"], [1048576, "MB"], [1024, "KB"]].find(s => bytes >= s[0]) ?? [1, "B"];
            return `${(bytes / step[0]).toFixed(step[0] === 1 ? 0 : 2)} ${step[1]}`;
        }

        function called(p: var): string {
            return (p.mounts?.includes("/") ? (face.item?.rootName ?? window.tr("Local Disk (C:)")) : p.label) || p.kind || p.device.replace("/dev/", "");
        }

        function status(p: var): string {
            if (p.locked)
                return window.tr("Encrypted");
            const about = [p.mounts.includes("/") ? window.tr("System") : "", p.mounts.some(m => /^\/(boot|efi)/.test(m)) ? window.tr("Boot") : "", p.swap ? window.tr("Swap") : "", p.ends && !p.mounts.length ? window.tr("Not mounted") : ""].filter(Boolean);
            return about.length ? window.tr("Online (%1)").arg(about.join(", ")) : window.tr("Online");
        }

        function run(args: var): void {
            if (window.working)
                return;
            window.working = true;
            worker.command = ["python3", Quickshell.shellPath("disks.py"), ...args];
            worker.running = true;
        }

        function tell(title: string, body: string): void {
            question.ask({ title, body, answers: [[window.tr("OK"), null]] });
        }

        function rename(p: var): void {
            question.ask({
                title: window.tr("Change the name of %1").arg(window.called(p)),
                body: window.tr("%1 characters at most.").arg(p.longest),
                prompt: "name",
                value: p.label,
                answers: [[window.tr("OK"), name => {
                    if (name !== p.label)
                        window.run(["label", p.device, name]);
                }], [window.tr("Cancel"), null]]
            });
        }

        function properties(p: var): void {
            window.tell(window.called(p), [
                [window.tr("Device"), p.device],
                [window.tr("File system"), p.fs || window.tr("None")],
                [window.tr("Status"), window.status(p)],
                [window.tr("Capacity"), window.size(p.size)],
                [window.tr("Free Space"), p.avail < 0 ? "" : window.size(p.avail)],
                [window.tr("Folder"), p.mounts.join(", ")],
                [window.tr("Volume ID"), p.uuid]
            ].filter(l => l[1]).map(l => `${l[0]}: ${l[1]}`).join("\n") + (p.locked ? "\n\n" + window.tr("Open it in the file manager and type its password.") : ""));
        }

        function later(text: string): var {
            return { text, key: window.tr("Not yet"), off: true };
        }

        function entries(p: var): var {
            if (p.free)
                return [window.later(window.tr("New Simple Volume..."))];
            const mounted = p.mounts.length > 0;
            return [
                { text: window.tr("Open"), off: !mounted, act: () => Quickshell.execDetached([Quickshell.shellPath("../files/open"), p.mounts[0]]) },
                mounted ? { text: window.tr("Unmount"), off: p.system, act: () => window.run(["unmount", p.device]) } : { text: window.tr("Mount"), off: !p.ends, act: () => window.run(["mount", p.device]) },
                null,
                { text: window.tr("Change Name..."), off: !p.names, act: () => window.rename(p) },
                { text: window.tr("Mount at start"), checked: p.start, off: p.start ? !p.startOurs : p.system || !p.ends, act: () => window.run(["start", p.device, p.start ? "no" : "yes"]) },
                null,
                window.later(window.tr("Format...")),
                window.later(window.tr("Extend Volume...")),
                window.later(window.tr("Shrink Volume...")),
                window.later(window.tr("Delete Volume...")),
                null,
                { text: window.tr("Properties"), act: () => window.properties(p) }
            ];
        }

        function menuAt(item: var, x: real, y: real, list: var): void {
            const at = item.mapToItem(window.overlay, x, y);
            menu.entries = list;
            menu.popup(at.x, at.y);
        }

        name: tr("Disk Management")
        iconName: "drive-harddisk"
        readonly property bool dotted: styleFile.style === "nothing"

        titleShown: !dotted
        fullscreen: face.item?.whole ?? false
        implicitWidth: 960
        implicitHeight: 640
        minimumSize: Qt.size(640, 420)

        FileView {
            id: styleFile

            property string style: ""

            function read(): void {
                let state = {};
                try {
                    state = JSON.parse(styleFile.text());
                } catch (e) {}
                styleFile.style = [state.name, state.fallback].includes("nothing") && state.name !== "windows" ? "nothing" : "";
            }

            path: Quickshell.env("MUDA_HYPR_PROFILE_STATE") || `${Quickshell.env("XDG_RUNTIME_DIR")}/hypr/${Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE")}/muda-profile.json`
            blockLoading: true
            watchChanges: true
            printErrors: false
            onFileChanged: reload()
            onLoaded: read()
        }

        Look {
            id: look

            style: window.dotted ? "nothing" : "windows"
            frame: window
        }

        Loader {
            id: face

            anchors.fill: parent
            active: window.dotted
            focus: active
            Component.onCompleted: setSource("nothing/Face.qml", { model: window, look: look })
            onLoaded: (item as Item).forceActiveFocus()
        }

        Process {
            id: reader

            running: true
            command: ["python3", Quickshell.shellPath("disks.py"), "state"]
            stdout: StdioCollector {
                onStreamFinished: {
                    window.loaded = true;
                    try {
                        const said = JSON.parse(text);
                        window.failed = said.ok ? "" : said.error;
                        window.disks = said.disks ?? [];
                        window.tools = said.tools ?? [];
                    } catch (e) {
                        window.failed = String(e);
                    }
                }
            }
        }

        Process {
            id: worker

            stdout: StdioCollector {
                onStreamFinished: {
                    window.working = false;
                    let said = { ok: false, error: window.tr("No answer") };
                    try {
                        said = JSON.parse(text);
                    } catch (e) {}
                    if (!said.ok)
                        window.tell(window.name, said.error);
                    soon.restart();
                }
            }
        }

        // Says something only when a disk changes
        Process {
            running: true
            command: ["setpriv", "--pdeathsig", "TERM", "gdbus", "monitor", "--system", "--dest", "org.freedesktop.UDisks2"]
            stdout: SplitParser {
                onRead: line => {
                    if (/InterfacesAdded|InterfacesRemoved|MountPoints|CleartextDevice|IdLabel|Configuration|is owned by/.test(line))
                        soon.restart();
                }
            }
        }

        Timer {
            id: soon

            interval: 300
            onTriggered: reader.running = true
        }

        FocusScope {
            anchors.fill: parent
            visible: !window.dotted
            focus: visible
            Keys.onPressed: event => {
                if (event.key === Qt.Key_F5)
                    reader.running = true;
            }

            // --- Menu row ---
            Row {
                id: bar

                x: 4
                height: 32

                IconButton {
                    id: actionButton

                    ui: window
                    text: window.tr("Action")
                    onClicked: {
                        const chosen = window.volumes.find(v => v.device === window.picked);
                        window.menuAt(actionButton, 0, height, [
                            { text: window.tr("Refresh"), key: "F5", act: () => reader.running = true },
                            ...(window.tools.length ? [{ text: window.tr("Open the partition program"), act: () => Quickshell.execDetached([window.tools[0]]) }] : []),
                            ...(chosen ? [null, ...window.entries(chosen)] : [])
                        ]);
                    }
                }
            }

            // --- Volumes ---
            Rectangle {
                id: list

                x: 8
                y: bar.height + 4
                width: parent.width - 16
                height: Math.round((parent.height - y - legend.height) * 0.4)
                color: window.sheet
                border.color: window.edge
                clip: true

                Row {
                    id: heads

                    x: 1
                    y: 1

                    Repeater {
                        model: window.columns

                        Item {
                            id: head

                            required property var modelData

                            width: (list.width - 2) * modelData[1]
                            height: 26

                            Words {
                                x: 8
                                width: parent.width - 12
                                anchors.verticalCenter: parent.verticalCenter
                                ui: window
                                color: window.dim
                                text: head.modelData[0]
                            }
                            Rectangle {
                                anchors.right: parent.right
                                width: 1
                                height: parent.height
                                color: window.edge
                            }
                        }
                    }
                }
                Rectangle {
                    y: 27
                    width: parent.width
                    height: 1
                    color: window.edge
                }

                ListView {
                    x: 1
                    y: 28
                    width: parent.width - 2
                    height: parent.height - 29
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    model: window.volumes
                    ScrollBar.vertical: ScrollBar {}

                    delegate: Rectangle {
                        id: line

                        required property var modelData
                        readonly property var cells: [window.called(modelData), window.tr("Simple"), modelData.fs, window.status(modelData), window.size(modelData.size), modelData.avail < 0 ? "" : window.size(modelData.avail), modelData.avail < 0 ? "" : Math.round(100 * modelData.avail / modelData.size) + " %"]

                        width: ListView.view.width
                        height: 24
                        color: window.picked === modelData.device ? Qt.alpha(window.accentColor, 0.25) : lineMouse.containsMouse ? window.hover : "transparent"

                        Row {
                            Repeater {
                                model: line.cells

                                Item {
                                    id: cell

                                    required property string modelData
                                    required property int index

                                    width: (list.width - 2) * window.columns[index][1]
                                    height: 24

                                    Image {
                                        visible: cell.index === 0
                                        x: 6
                                        y: 4
                                        width: 16
                                        height: 16
                                        sourceSize: Qt.size(32, 32)
                                        source: cell.index === 0 ? Quickshell.iconPath("drive-harddisk", true) : ""
                                    }
                                    Words {
                                        x: cell.index === 0 ? 28 : 8
                                        width: parent.width - x - 4
                                        anchors.verticalCenter: parent.verticalCenter
                                        ui: window
                                        text: cell.modelData
                                    }
                                }
                            }
                        }
                        MouseArea {
                            id: lineMouse

                            anchors.fill: parent
                            hoverEnabled: true
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            onClicked: mouse => {
                                window.picked = line.modelData.device;
                                if (mouse.button === Qt.RightButton)
                                    window.menuAt(line, mouse.x, mouse.y, window.entries(line.modelData));
                            }
                            onDoubleClicked: mouse => {
                                if (mouse.button === Qt.LeftButton)
                                    window.properties(line.modelData);
                            }
                        }
                    }
                }
            }

            // --- Disks ---
            Rectangle {
                id: map

                x: 8
                y: list.y + list.height + 6
                width: parent.width - 16
                height: parent.height - y - legend.height
                color: window.sheet
                border.color: window.edge

                Words {
                    anchors.centerIn: parent
                    width: parent.width - 40
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.Wrap
                    ui: window
                    color: window.dim
                    size: 14
                    text: !window.loaded ? window.tr("Reading the disks...") : window.failed !== "" ? window.tr("The disks cannot be read. This needs the service UDisks2 (package udisks2).") + "\n" + window.failed : window.disks.length ? "" : window.tr("No disks found")
                }

                ListView {
                    anchors.fill: parent
                    anchors.margins: 1
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    model: window.disks
                    ScrollBar.vertical: ScrollBar {}

                    delegate: Item {
                        id: disk

                        required property var modelData
                        required property int index
                        readonly property real room: width - 136 - 4 * modelData.parts.length
                        // Small partitions stay readable: every one gets a base, the rest goes by size
                        readonly property real base: Math.min(90, room / Math.max(1, modelData.parts.length))
                        readonly property real sum: modelData.parts.reduce((n, p) => n + p.size, 0)

                        width: ListView.view.width
                        height: 104

                        Rectangle {
                            x: 6
                            y: 6
                            width: 120
                            height: 92
                            color: window.base
                            border.color: window.edge

                            Column {
                                x: 8
                                y: 8
                                width: parent.width - 12
                                spacing: 2

                                Words {
                                    width: parent.width
                                    ui: window
                                    strong: true
                                    text: disk.modelData.kind === "cd" ? window.tr("CD-ROM %1").arg(disk.index) : window.tr("Disk %1").arg(disk.index)
                                }
                                Words {
                                    width: parent.width
                                    ui: window
                                    text: disk.modelData.kind === "removable" ? window.tr("Removable") : window.tr("Basic")
                                }
                                Words {
                                    width: parent.width
                                    ui: window
                                    text: window.size(disk.modelData.size)
                                }
                                Words {
                                    width: parent.width
                                    ui: window
                                    text: window.tr("Online")
                                }
                            }
                            MouseArea {
                                anchors.fill: parent
                                acceptedButtons: Qt.LeftButton | Qt.RightButton
                                onClicked: mouse => {
                                    if (mouse.button === Qt.RightButton)
                                        window.menuAt(this, mouse.x, mouse.y, [
                                            {
                                                text: window.tr("Properties"),
                                                act: () => window.tell(disk.modelData.name || disk.modelData.device, [[window.tr("Device"), disk.modelData.device], [window.tr("Capacity"), window.size(disk.modelData.size)], [window.tr("Partition style"), ({ gpt: "GPT", dos: "MBR" })[disk.modelData.table] ?? window.tr("None")], [window.tr("Connection"), disk.modelData.bus.toUpperCase()]].filter(l => l[1]).map(l => `${l[0]}: ${l[1]}`).join("\n"))
                                            }
                                        ]);
                                }
                            }
                        }

                        Row {
                            x: 130
                            y: 6
                            spacing: 4

                            Repeater {
                                model: disk.modelData.parts

                                Rectangle {
                                    id: part

                                    required property var modelData
                                    readonly property bool chosen: !modelData.free && window.picked === modelData.device

                                    width: disk.base + Math.max(0, disk.room - disk.base * disk.modelData.parts.length) * modelData.size / Math.max(1, disk.sum)
                                    height: 92
                                    color: part.chosen ? Qt.alpha(window.accentColor, 0.18) : partMouse.containsMouse ? window.hover : window.sheet
                                    border.color: part.chosen ? window.accentColor : window.edge
                                    clip: true

                                    Rectangle {
                                        width: parent.width
                                        height: 10
                                        color: part.modelData.free ? window.empty : window.primary
                                    }
                                    Column {
                                        x: 8
                                        y: 18
                                        width: parent.width - 12
                                        spacing: 2

                                        Words {
                                            width: parent.width
                                            visible: !part.modelData.free
                                            ui: window
                                            strong: true
                                            text: part.modelData.free ? "" : window.called(part.modelData)
                                        }
                                        Words {
                                            width: parent.width
                                            ui: window
                                            text: `${window.size(part.modelData.size)} ${part.modelData.fs}`
                                        }
                                        Words {
                                            width: parent.width
                                            ui: window
                                            text: part.modelData.free ? window.tr("Unallocated") : window.status(part.modelData)
                                        }
                                    }
                                    MouseArea {
                                        id: partMouse

                                        anchors.fill: parent
                                        hoverEnabled: true
                                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                                        onClicked: mouse => {
                                            window.picked = part.modelData.device;
                                            if (mouse.button === Qt.RightButton)
                                                window.menuAt(part, mouse.x, mouse.y, window.entries(part.modelData));
                                        }
                                        onDoubleClicked: mouse => {
                                            if (mouse.button === Qt.LeftButton && !part.modelData.free)
                                                window.properties(part.modelData);
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            Row {
                id: legend

                x: 12
                anchors.bottom: parent.bottom
                height: 28
                spacing: 6

                Repeater {
                    model: [[window.empty, window.tr("Unallocated")], [window.primary, window.tr("Primary partition")]]

                    Row {
                        id: mark

                        required property var modelData

                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 6
                        rightPadding: 12

                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 10
                            height: 10
                            color: mark.modelData[0]
                        }
                        Words {
                            ui: window
                            text: mark.modelData[1]
                        }
                    }
                }
            }
        }

        Menu {
            id: menu

            parent: window.overlay
            ui: window
            width: 260
            // Stays inside the window, also when its new entries make it taller
            margins: 4
        }

        Question {
            id: question

            parent: window.overlay
            ui: window.dotted ? look : window
        }
    }
}
