//@ pragma UseQApplication
//@ pragma AppId muda-properties
//@ pragma ShellId muda-properties
// SPDX-License-Identifier: GPL-3.0-or-later
// Properties of a file, folder, drive, app or several files, with the places and sizes of the
// property sheet of Windows 11 at 100 %. properties/facts.py reads and changes the files.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls.Basic
import Quickshell
import Quickshell.Io
import "kit"
import "properties"

ShellRoot {
    Frame {
        id: window

        readonly property var sheet: dark ? ({ page: "#2b2b2b", field: "#1f1f1f", line: "#3d3d3d", button: "#333333", buttonHover: "#3d3d3d", buttonPressed: "#2a2a2a", disabled: "#2a2a2a", edge: "#5a5a5a", edgeOff: "#3a3a3a", mark: "#9a9a9a", group: "#99ebff" })
            : ({ page: "#ffffff", field: "#ffffff", line: "#dcdcdc", button: "#fdfdfd", buttonHover: "#e0eef9", buttonPressed: "#cce4f7", disabled: "#f5f5f5", edge: "#d0d0d0", edgeOff: "#e5e5e5", mark: "#868686", group: "#003399" })
        readonly property string helper: decodeURIComponent(Qt.resolvedUrl("properties/facts.py").toString().replace("file://", ""))
        property var paths: JSON.parse(Quickshell.env("MUDA_TWIN_FILES") || "[]")
        property var facts: ({ items: [], count: 0 })
        property var counted: ({ files: 0, folders: 0, bytes: 0, disk: 0, done: false })
        property var changes: ({})
        property bool closeAfter: false
        property string tab: "general"
        readonly property var item: facts.items.length === 1 && facts.count === 1 ? facts.items[0] : null
        readonly property bool many: facts.count > 1
        readonly property string kind: item?.app ? "app" : (item?.kind ?? "many")
        readonly property string driveName: item?.drive ? item.path === "/" ? `${tr("Local Disk")} (C:)` : `${item.drive.label || tr("Local Disk")} (${item.path})` : ""
        readonly property bool dirty: Object.keys(changes).length > 0
        readonly property int mode: changes.mode ?? item?.mode ?? 0
        readonly property var tabs: {
            const list = [{ id: "general", text: window.tr("General") }];
            if (!window.item)
                return list;
            if (window.kind === "app")
                list.push({ id: "shortcut", text: window.tr("Shortcut") });
            if (!window.item.link)
                list.push({ id: "security", text: window.tr("Security") });
            if (window.kind !== "drive")
                list.push({ id: "details", text: window.tr("Details") });
            if (window.item.older?.length)
                list.push({ id: "older", text: window.tr("Previous Versions") });
            return list;
        }

        function picture(names: var): string {
            for (const n of names) {
                if (!n)
                    continue;
                if (n.startsWith("/"))
                    return `file://${encodeURI(n)}`;
                const found = Quickshell.iconPath(n, true);
                if (found)
                    return found;
            }
            return "";
        }

        function number(n: real): string {
            return Number(n).toLocaleString(Qt.locale(), "f", 0);
        }

        // Windows shows three digits and cuts the rest off: 1.23 MB, 12.3 MB, 123 MB
        function short(n: real): string {
            if (n < 1024)
                return window.tr("%1 bytes").arg(window.number(n));
            let unit = -1;
            while (n >= 1000 && unit < 4) {
                n /= 1024;
                unit++;
            }
            const digits = n >= 100 ? 0 : n >= 10 ? 1 : 2;
            const cut = Math.floor(n * Math.pow(10, digits)) / Math.pow(10, digits);
            return `${cut.toLocaleString(Qt.locale(), "f", digits)} ${["KB", "MB", "GB", "TB", "PB"][unit]}`;
        }

        function both(n: real): string {
            return n < 1024 ? window.short(n) : window.tr("%1 (%2 bytes)").arg(window.short(n)).arg(window.number(n));
        }

        function when(seconds: real): string {
            if (!seconds)
                return "";
            const d = new Date(seconds * 1000);
            const clock = Qt.locale().timeFormat(Locale.LongFormat).replace(/\s*\(?t+\)?/, "");
            return `${d.toLocaleDateString(Qt.locale(), Locale.LongFormat)}, ${d.toLocaleTimeString(Qt.locale(), clock)}`;
        }

        function shortWhen(seconds: real): string {
            const d = new Date(seconds * 1000);
            return `${d.toLocaleDateString(Qt.locale(), Locale.ShortFormat)} ${d.toLocaleTimeString(Qt.locale(), Locale.ShortFormat)}`;
        }

        function typeOf(item: var): string {
            if (item.link)
                return window.tr("Shortcut");
            if (item.kind === "folder")
                return window.tr("File folder");
            if (item.kind === "drive")
                return window.tr("Local Disk");
            const known = { txt: window.tr("Text Document"), zip: window.tr("Compressed (zipped) Folder"), desktop: window.tr("Shortcut"), exe: window.tr("Application"), lnk: window.tr("Shortcut"), sh: window.tr("Shell Script"), ini: window.tr("Configuration settings"), rtf: window.tr("Rich Text Document") };
            return known[item.ext] ?? (item.ext ? window.tr("%1 File").arg(item.ext.toUpperCase()) : window.tr("File"));
        }

        function change(key: string, value: var, was: var): void {
            const next = Object.assign({}, window.changes);
            if (value === was)
                delete next[key];
            else
                next[key] = value;
            window.changes = next;
        }

        function setBits(mask: int, on: bool): void {
            window.change("mode", on ? window.mode | mask : window.mode & ~mask, window.item.mode);
        }

        function say(text: string): void {
            question.ask({ title: window.facts.items.length ? window.tr("Properties") : window.tr("Item not found"), body: text, answers: [[window.tr("OK"), () => {
                if (!window.facts.items.length)
                    Qt.quit();
            }]] });
        }

        function save(close: bool): void {
            window.closeAfter = close;
            if (!window.dirty) {
                if (close)
                    Qt.quit();
                return;
            }
            const ending = name => /[^.].*\.([^.]*)$/.exec(name)?.[1] ?? "";
            if (window.changes.name !== undefined && window.item.kind === "file" && ending(window.changes.name) !== ending(window.item.name))
                return question.ask({ title: window.tr("Rename"), body: window.tr("If you change a file name extension, the file might become unusable.\n\nAre you sure you want to change it?"), answers: [[window.tr("Yes"), () => window.sure()], [window.tr("No"), null]] });
            window.sure();
        }

        function sure(): void {
            if (window.changes.readonly !== undefined && window.facts.items.some(i => i.kind === "folder"))
                return question.ask({ title: window.tr("Confirm Attribute Changes"), body: window.tr("You have chosen to make the following attribute changes:\n\n      %1\n\nThis applies to all files in the folder and its subfolders.").arg(window.changes.readonly ? window.tr("read-only") : window.tr("unset read-only")), answers: [[window.tr("OK"), () => window.write()], [window.tr("Cancel"), null]] });
            window.write();
        }

        function write(): void {
            applier.running = true;
            applier.write(JSON.stringify({ items: window.facts.items.map(i => ({ path: i.path, dev: i.dev, ino: i.ino })), set: window.changes }) + "\n");
        }

        function answerOf(text: string): var {
            try {
                return JSON.parse(text);
            } catch (e) {
                return { ok: false, error: window.tr("Properties cannot be read") };
            }
        }

        plainTitle: false
        titleItems: [
            Image {
                x: 10
                y: 8
                width: 16
                height: 16
                sourceSize: Qt.size(48, 48)
                mipmap: true
                source: bigIcon.source
            },
            Words {
                x: 32
                width: parent.width - 36
                height: parent.height
                verticalAlignment: Text.AlignVCenter
                ui: window
                text: window.name
            }
        ]
        name: many ? window.tr("%1, ... Properties").arg(facts.items[0].name) : window.tr("%1 Properties").arg(kind === "drive" ? driveName : item?.app?.name || item?.name || "")
        iconName: ""
        base: dark ? "#202020" : "#f0f0f0"
        captions: ["close"]
        implicitWidth: 363
        implicitHeight: 512
        minimumSize: Qt.size(363, 512)
        maximumSize: Qt.size(363, 512)

        Process {
            id: reader

            running: true
            command: ["python3", window.helper, "info"].concat(window.paths)
            stdout: StdioCollector {
                onStreamFinished: {
                    const got = window.answerOf(text);
                    if (!got.ok)
                        return window.say(got.error);
                    window.changes = ({});
                    window.paths = got.paths;
                    window.facts = got;
                    if (!window.tabs.some(t => t.id === window.tab))
                        window.tab = "general";
                    if (!window.item || window.kind !== "drive")
                        counter.running = true;
                }
            }
        }

        Process {
            id: counter

            command: ["python3", window.helper, "size"].concat(window.paths)
            stdout: SplitParser {
                onRead: line => window.counted = JSON.parse(line)
            }
        }

        Process {
            id: applier

            command: ["python3", window.helper, "apply"]
            stdinEnabled: true
            stdout: StdioCollector {
                onStreamFinished: {
                    const got = window.answerOf(text);
                    if (!got.ok)
                        return window.say(got.error);
                    if (window.closeAfter)
                        return Qt.quit();
                    window.paths = got.paths;
                    counter.running = false;
                    reader.running = true;
                }
            }
        }

        Process {
            id: finder

            command: ["python3", window.helper, "apps", window.item?.path ?? ""]
            stdout: StdioCollector {
                onStreamFinished: {
                    const got = window.answerOf(text);
                    if (got.ok)
                        chooser.show(got);
                    else
                        window.say(got.error);
                }
            }
        }

        Process {
            id: setter

            stdout: StdioCollector {
                onStreamFinished: {
                    const got = window.answerOf(text);
                    if (!got.ok)
                        window.say(got.error ?? window.tr("The app could not be set"));
                    // Reads only the program again; what the user is changing stays
                    refresher.running = true;
                }
            }
        }

        Process {
            id: refresher

            command: ["python3", window.helper, "info"].concat(window.paths)
            stdout: StdioCollector {
                onStreamFinished: {
                    const got = window.answerOf(text);
                    if (got.ok)
                        window.facts = got;
                }
            }
        }

        // --- Tabs ---
        FocusScope {
            anchors.fill: parent
            focus: true
            Keys.onEscapePressed: Qt.quit()
            Keys.onReturnPressed: window.save(true)
            Keys.onPressed: event => {
                if (event.modifiers & Qt.ControlModifier && (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab)) {
                    const at = window.tabs.findIndex(t => t.id === window.tab);
                    window.tab = window.tabs[(at + (event.key === Qt.Key_Tab ? 1 : window.tabs.length - 1)) % window.tabs.length].id;
                    event.accepted = true;
                }
            }

            Rectangle {
                id: page

                x: 7
                y: 27
                width: parent.width - 14
                height: parent.height - 27 - 39
                color: window.sheet.page
                border.color: window.sheet.line
            }

            Row {
                x: 9
                y: 6

                Repeater {
                    model: window.tabs

                    Item {
                        id: tabItem

                        required property var modelData
                        readonly property bool on: window.tab === modelData.id

                        width: tabText.implicitWidth + 13
                        height: 22
                        z: on ? 1 : 0

                        Rectangle {
                            x: tabItem.on ? -2 : 0
                            y: tabItem.on ? -2 : 0
                            width: parent.width + (tabItem.on ? 4 : 1)
                            height: tabItem.on ? 25 : 22
                            topLeftRadius: 3
                            topRightRadius: 3
                            color: tabItem.on ? window.sheet.page : tabMouse.containsMouse ? window.sheet.buttonHover : window.base
                            border.color: window.sheet.line
                        }

                        // The chosen tab and its page are one sheet
                        Rectangle {
                            visible: tabItem.on
                            x: -1
                            y: 20
                            width: parent.width + 2
                            height: 4
                            color: window.sheet.page
                        }

                        Words {
                            id: tabText

                            anchors.centerIn: parent
                            anchors.verticalCenterOffset: tabItem.on ? -1 : 0
                            ui: window
                            text: tabItem.modelData.text
                        }

                        MouseArea {
                            id: tabMouse

                            anchors.fill: parent
                            hoverEnabled: true
                            onClicked: window.tab = tabItem.modelData.id
                        }
                    }
                }
            }

            // --- General ---
            Column {
                visible: window.tab === "general" && window.facts.items.length > 0
                x: page.x + 12
                y: page.y + 12
                width: page.width - 24

                Item {
                    width: parent.width
                    height: 40

                    Image {
                        id: bigIcon

                        width: 32
                        height: 32
                        sourceSize: Qt.size(64, 64)
                        mipmap: true
                        source: !window.item ? window.picture(["text-x-generic"])
                            : window.kind === "drive" ? window.picture(["drive-harddisk"])
                            : window.kind === "app" ? window.picture([window.item.app.icon, "application-x-executable"])
                            : window.picture((window.item.icons ?? []).concat([window.kind === "folder" ? "folder" : "text-x-generic"]))
                    }

                    Rectangle {
                        visible: window.item !== null
                        x: 70
                        y: 5
                        width: parent.width - 70
                        height: 23
                        radius: 3
                        color: window.sheet.field
                        border.color: window.sheet.edge

                        // Blue line under the field that is being written in
                        Rectangle {
                            visible: nameField.activeFocus && !nameField.readOnly
                            anchors.bottom: parent.bottom
                            x: 1
                            width: parent.width - 2
                            height: 2
                            radius: 1
                            color: window.accentColor
                        }

                        TextInput {
                            id: nameField

                            anchors.fill: parent
                            anchors.leftMargin: 5
                            anchors.rightMargin: 5
                            verticalAlignment: TextInput.AlignVCenter
                            clip: true
                            selectByMouse: true
                            activeFocusOnTab: true
                            readOnly: !window.item?.movable || window.kind === "drive"
                            text: window.item ? (window.kind === "drive" ? window.driveName : window.item.name) : ""
                            color: window.text
                            selectionColor: window.accentColor
                            selectedTextColor: window.accentInk
                            font.family: window.font
                            font.pixelSize: 12
                            renderType: Text.NativeRendering
                            onTextEdited: window.change("name", text, window.item.name)

                            Connections {
                                target: window

                                function onFactsChanged(): void {
                                    if (window.item && window.changes.name === undefined)
                                        nameField.text = window.kind === "drive" ? window.driveName : window.item.name;
                                }
                            }

                            HoverHandler {
                                cursorShape: Qt.IBeamCursor
                            }
                        }
                    }

                    Words {
                        visible: window.many
                        x: 70
                        y: 9
                        ui: window
                        text: {
                            const folders = window.facts.items.filter(i => i.kind !== "file").length;
                            return window.tr("%1 Files, %2 Folders").arg(window.number(window.facts.count - folders)).arg(window.number(folders));
                        }
                    }
                }

                Etched {}

                Fact {
                    ui: window
                    name: window.item?.kind === "file" ? window.tr("Type of file:") : window.tr("Type:")
                    value: {
                        if (window.item)
                            return window.typeOf(window.item) + (window.item.ext && window.item.kind === "file" && !window.item.link ? ` (.${window.item.ext})` : "");
                        const kinds = window.facts.items.map(i => window.typeOf(i));
                        return kinds.length && kinds.every(k => k === kinds[0]) ? window.tr("All of type %1").arg(kinds[0]) : window.tr("Multiple Types");
                    }
                }

                Fact {
                    ui: window
                    name: window.tr("File system:")
                    value: window.item?.drive?.system ?? ""
                }

                Item {
                    visible: window.item?.kind === "file" && !window.item.link && window.kind !== "app"
                    width: parent.width
                    height: 29

                    Words {
                        anchors.verticalCenter: parent.verticalCenter
                        ui: window
                        text: window.tr("Opens with:")
                    }

                    Image {
                        x: 82
                        anchors.verticalCenter: parent.verticalCenter
                        width: 16
                        height: 16
                        sourceSize: Qt.size(32, 32)
                        source: window.item?.opens ? window.picture([window.item.opens.icon, "application-x-executable"]) : ""
                    }

                    Words {
                        x: window.item?.opens ? 104 : 82
                        width: changeButton.x - x - 6
                        anchors.verticalCenter: parent.verticalCenter
                        ui: window
                        text: window.item?.opens?.name ?? window.tr("Pick an app")
                    }

                    PushButton {
                        id: changeButton

                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        ui: window
                        text: window.tr("Change...")
                        onClicked: finder.running = true
                    }
                }

                Etched {
                    visible: window.item?.kind === "file"
                }

                Fact {
                    ui: window
                    name: window.tr("Location:")
                    value: {
                        if (window.item)
                            return window.kind === "drive" ? "" : window.item.folder;
                        const first = window.facts.items[0]?.folder ?? "";
                        return window.facts.items.every(i => i.folder === first) ? window.tr("All in %1").arg(first) : window.tr("Various folders");
                    }
                }

                Fact {
                    ui: window
                    name: window.tr("Target:")
                    value: window.item?.link ?? ""
                }

                Fact {
                    ui: window
                    name: window.tr("Size:")
                    value: window.kind === "drive" ? "" : window.both(window.counted.bytes)
                }

                Fact {
                    ui: window
                    name: window.tr("Size on disk:")
                    value: window.kind === "drive" ? "" : window.both(window.counted.disk)
                }

                Fact {
                    ui: window
                    name: window.tr("Contains:")
                    value: window.kind === "folder" ? window.tr("%1 Files, %2 Folders").arg(window.number(window.counted.files)).arg(window.number(window.counted.folders)) : ""
                }

                Etched {
                    visible: window.item !== null && window.kind !== "drive"
                }

                Fact {
                    ui: window
                    name: window.tr("Created:")
                    value: window.kind === "drive" ? "" : window.when(window.item?.created ?? 0)
                }

                Fact {
                    ui: window
                    name: window.tr("Modified:")
                    value: window.item?.kind === "file" ? window.when(window.item.modified) : ""
                }

                Fact {
                    ui: window
                    name: window.tr("Accessed:")
                    value: window.item?.kind === "file" ? window.when(window.item.accessed) : ""
                }

                // Drive: used, free, capacity and the ring
                Column {
                    id: driveBox

                    readonly property var drive: window.item?.drive ?? null

                    visible: drive !== null
                    width: parent.width

                    Etched {}

                    Repeater {
                        model: [[window.tr("Used space:"), "used", "#26a0da"], [window.tr("Free space:"), "free", window.dark ? "#5c5c5c" : "#e6e6e6"], [window.tr("Capacity:"), "all", ""]]

                        Item {
                            id: spaceRow

                            required property var modelData
                            readonly property real amount: driveBox.drive?.[modelData[1]] ?? 0

                            width: parent.width
                            height: modelData[2] ? 24 : 34

                            Rectangle {
                                visible: spaceRow.modelData[2] !== ""
                                anchors.verticalCenter: parent.verticalCenter
                                width: 13
                                height: 13
                                radius: 2
                                color: spaceRow.modelData[2] || "transparent"
                                border.color: window.sheet.edge
                            }

                            Words {
                                x: 22
                                anchors.verticalCenter: parent.verticalCenter
                                ui: window
                                text: spaceRow.modelData[0]
                            }

                            Words {
                                anchors.right: parent.right
                                anchors.rightMargin: 74
                                anchors.verticalCenter: parent.verticalCenter
                                ui: window
                                text: window.tr("%1 bytes").arg(window.number(spaceRow.amount))
                            }

                            Words {
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                ui: window
                                text: window.short(spaceRow.amount)
                            }
                        }
                    }

                    Canvas {
                        id: ring

                        readonly property real part: driveBox.drive ? driveBox.drive.used / Math.max(1, driveBox.drive.used + driveBox.drive.free) : 0

                        anchors.horizontalCenter: parent.horizontalCenter
                        width: 96
                        height: 96
                        onPartChanged: requestPaint()
                        onPaint: {
                            const c = getContext("2d");
                            c.reset();
                            c.lineWidth = 17;
                            const turn = (from, to, colour) => {
                                c.beginPath();
                                c.strokeStyle = colour;
                                c.arc(48, 48, 38, from - Math.PI / 2, to - Math.PI / 2);
                                c.stroke();
                            };
                            turn(0, 2 * Math.PI, window.dark ? "#5c5c5c" : "#e6e6e6");
                            turn(0, 2 * Math.PI * ring.part, "#26a0da");
                        }
                    }

                    Words {
                        anchors.horizontalCenter: parent.horizontalCenter
                        topPadding: 8
                        ui: window
                        text: window.tr("Drive %1").arg(window.item?.path ?? "")
                    }
                }

                Etched {
                    visible: window.kind !== "drive"
                }

                Item {
                    visible: window.kind !== "drive"
                    width: parent.width
                    height: 44

                    Words {
                        y: 4
                        ui: window
                        text: window.tr("Attributes:")
                    }

                    Tick {
                        id: readOnlyTick

                        // One file: the same rights as on the page Security. Folders: the files in them
                        readonly property bool single: window.item?.kind === "file"
                        readonly property bool all: window.facts.items.every(i => i.kind === "file" && i.readonly)
                        readonly property bool none: window.facts.items.every(i => i.kind === "file" && !i.readonly)

                        x: 82
                        y: 3
                        ui: window
                        enabled: window.facts.items.every(i => i.mine && !i.link) && window.facts.count === window.facts.items.length
                        text: window.kind === "folder" ? window.tr("Read-only (Only applies to files in folder)") : window.tr("Read-only")
                        on: single ? !(window.mode & 128) : window.changes.readonly ?? all
                        some: !single && window.changes.readonly === undefined && !all && !none
                        onToggled: {
                            if (single)
                                window.setBits(on ? 128 : 146, on);
                            else
                                window.change("readonly", some ? true : !on, all ? true : none ? false : null);
                        }
                    }

                    Tick {
                        readonly property bool was: window.facts.items.every(i => i.hidden)
                        readonly property bool mixed: !was && window.facts.items.some(i => i.hidden)

                        x: window.kind === "folder" ? 82 : 82 + readOnlyTick.implicitWidth + 28
                        y: window.kind === "folder" ? 24 : 3
                        ui: window
                        enabled: window.facts.items.every(i => i.movable) && window.facts.count === window.facts.items.length
                        text: window.tr("Hidden")
                        on: window.changes.hidden ?? was
                        some: mixed && window.changes.hidden === undefined
                        onToggled: window.change("hidden", some ? true : !on, mixed ? null : was)
                    }
                }
            }

            // --- Shortcut: what an app starts ---
            Column {
                visible: window.tab === "shortcut"
                x: page.x + 12
                y: page.y + 12
                width: page.width - 24

                Item {
                    width: parent.width
                    height: 44

                    Image {
                        width: 32
                        height: 32
                        sourceSize: Qt.size(64, 64)
                        mipmap: true
                        source: window.item?.app ? window.picture([window.item.app.icon, "application-x-executable"]) : ""
                    }

                    Words {
                        x: 82
                        y: 9
                        width: parent.width - 82
                        ui: window
                        text: window.item?.app?.name ?? ""
                    }
                }

                Etched {}

                Fact {
                    ui: window
                    name: window.tr("Target type:")
                    value: window.tr("Application")
                }

                Fact {
                    ui: window
                    name: window.tr("Target:")
                    value: window.item?.app?.exec ?? ""
                }

                Fact {
                    ui: window
                    name: window.tr("Shortcut file:")
                    value: window.item?.app?.file ?? ""
                }

                Etched {}

                PushButton {
                    ui: window
                    text: window.tr("Open File Location")
                    onClicked: Quickshell.execDetached([Quickshell.shellPath("../files/open"), "--select", window.item.app.file])
                }
            }

            // --- Security: owner, group and everyone, with rights that really change ---
            Column {
                id: security

                property int who: 0
                readonly property int shift: [6, 3, 0][who]
                readonly property int bits: (window.mode >> shift) & 7
                readonly property bool folder: window.item?.kind !== "file"
                readonly property var people: [window.item?.owner ?? "", window.changes.group ?? window.item?.group ?? "", window.tr("Everyone")]

                visible: window.tab === "security"
                x: page.x + 12
                y: page.y + 12
                width: page.width - 24
                spacing: 6

                Row {
                    Words {
                        width: 82
                        ui: window
                        text: window.tr("Object name:")
                    }

                    Words {
                        width: security.width - 82
                        ui: window
                        elide: Text.ElideMiddle
                        text: window.item?.path ?? ""
                    }
                }

                Words {
                    topPadding: 6
                    ui: window
                    text: window.tr("Group or user names:")
                }

                Rectangle {
                    width: parent.width
                    height: 76
                    color: window.sheet.field
                    border.color: window.sheet.edge

                    Repeater {
                        model: [window.tr("Owner"), window.tr("Group"), ""]

                        Rectangle {
                            id: person

                            required property string modelData
                            required property int index
                            readonly property bool on: security.who === index

                            x: 1
                            y: 2 + index * 24
                            width: parent.width - 2
                            height: 24
                            color: on ? (window.dark ? "#3d4f5c" : "#cce8ff") : personMouse.containsMouse ? (window.dark ? "#333c42" : "#e5f3ff") : "transparent"

                            Image {
                                x: 5
                                anchors.verticalCenter: parent.verticalCenter
                                width: 16
                                height: 16
                                sourceSize: Qt.size(32, 32)
                                source: window.picture(person.index === 0 ? ["user-identity", "system-users", "avatar-default"] : ["system-users", "user-group-properties", "user-identity"])
                            }

                            Words {
                                x: 27
                                width: parent.width - 32
                                anchors.verticalCenter: parent.verticalCenter
                                ui: window
                                text: security.people[person.index] + (person.modelData ? ` (${person.modelData})` : "")
                            }

                            MouseArea {
                                id: personMouse

                                anchors.fill: parent
                                hoverEnabled: true
                                onClicked: security.who = person.index
                            }
                        }
                    }
                }

                Item {
                    width: parent.width
                    height: 25

                    Words {
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - groupButton.width - 8
                        ui: window
                        text: window.item?.mine ? window.tr("To use another group, click Change.") : window.tr("Only the owner can change permissions.")
                    }

                    PushButton {
                        id: groupButton

                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        ui: window
                        enabled: Boolean(window.item?.mine) && (window.item?.groups?.length ?? 0) > 1
                        text: window.tr("Change...")
                        onClicked: {
                            groups.entries = window.item.groups.map(g => ({ text: g, checked: g === security.people[1], act: () => window.change("group", g, window.item.group) }));
                            groups.popup(page.x + page.width - 232, 150);
                        }
                    }
                }

                Item {
                    width: parent.width
                    height: 16

                    Words {
                        width: parent.width - 60
                        ui: window
                        text: window.tr("Permissions for %1").arg(security.people[security.who])
                    }

                    Words {
                        anchors.right: parent.right
                        anchors.rightMargin: 12
                        ui: window
                        text: window.tr("Allow")
                    }
                }

                Rectangle {
                    width: parent.width
                    height: 112
                    color: window.sheet.field
                    border.color: window.sheet.edge

                    Repeater {
                        // [name, bits it needs, bits taken away again]
                        model: [[window.tr("Full control"), 7, 2], [window.tr("Modify"), security.folder ? 7 : 6, 2], [security.folder ? window.tr("List folder contents") : window.tr("Read & execute"), 5, 1], [window.tr("Read"), 4, 4], [window.tr("Write"), 2, 2]]

                        Item {
                            id: right

                            required property var modelData
                            required property int index

                            x: 1
                            y: 3 + index * 21
                            width: parent.width - 2
                            height: 21

                            Words {
                                x: 6
                                anchors.verticalCenter: parent.verticalCenter
                                ui: window
                                text: right.modelData[0]
                            }

                            Tick {
                                anchors.right: parent.right
                                anchors.rightMargin: 21
                                anchors.verticalCenter: parent.verticalCenter
                                ui: window
                                enabled: Boolean(window.item?.mine)
                                on: (security.bits & right.modelData[1]) === right.modelData[1]
                                onToggled: window.setBits((on ? right.modelData[2] : right.modelData[1]) << security.shift, !on)
                            }
                        }
                    }
                }
            }

            // --- Details ---
            Item {
                visible: window.tab === "details"
                x: page.x + 12
                y: page.y + 12
                width: page.width - 24
                height: page.height - 24

                Rectangle {
                    anchors.fill: parent
                    color: window.sheet.field
                    border.color: window.sheet.edge
                }

                Words {
                    x: 8
                    y: 5
                    ui: window
                    text: window.tr("Property")
                }

                Words {
                    x: 124
                    y: 5
                    ui: window
                    text: window.tr("Value")
                }

                Rectangle {
                    x: 1
                    y: 25
                    width: parent.width - 2
                    height: 1
                    color: window.sheet.line
                }

                ListView {
                    id: details

                    x: 1
                    y: 27
                    width: parent.width - 2
                    height: parent.height - 28
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    ScrollBar.vertical: Bar { ui: window }
                    model: {
                        const f = window.item;
                        if (!f)
                            return [];
                        const rows = [];
                        const group = (name, list) => {
                            const full = list.filter(r => r[1]);
                            if (full.length)
                                rows.push({ head: name }, ...full.map(r => ({ name: r[0], value: String(r[1]) })));
                        };
                        const m = f.media ?? {};
                        const t = m.tags ?? {};
                        const image = f.mime.startsWith("image/");
                        const clock = s => [Math.floor(s / 3600), Math.floor(s / 60) % 60, Math.floor(s) % 60].map(n => String(n).padStart(2, "0")).join(":");
                        group(window.tr("Description"), [[window.tr("Title"), t.title], [window.tr("Subject"), t.subject], [window.tr("Comments"), t.comment]]);
                        if (image)
                            group(window.tr("Image"), [[window.tr("Dimensions"), m.width ? `${m.width} x ${m.height}` : ""], [window.tr("Width"), m.width ? window.tr("%1 pixels").arg(m.width) : ""], [window.tr("Height"), m.height ? window.tr("%1 pixels").arg(m.height) : ""]]);
                        else if (m.width && f.mime.startsWith("video/"))
                            group(window.tr("Video"), [[window.tr("Length"), clock(m.seconds)], [window.tr("Frame width"), m.width], [window.tr("Frame height"), m.height], [window.tr("Frame rate"), m.frames ? window.tr("%1 frames/second").arg(m.frames) : ""], [window.tr("Total bitrate"), m.bits ? `${Math.round(m.bits / 1000)}kbps` : ""]]);
                        group(window.tr("Media"), [[window.tr("Contributing artists"), t.artist], [window.tr("Album artist"), t.album_artist], [window.tr("Album"), t.album], [window.tr("Year"), t.date], ["#", t.track], [window.tr("Genre"), t.genre], [window.tr("Length"), f.mime.startsWith("audio/") && m.seconds ? clock(m.seconds) : ""]]);
                        if (m.rate)
                            group(window.tr("Audio"), [[window.tr("Bit rate"), f.mime.startsWith("audio/") && m.bits ? `${Math.round(m.bits / 1000)}kbps` : ""], [window.tr("Channels"), m.channels === 1 ? window.tr("1 (mono)") : m.channels === 2 ? window.tr("2 (stereo)") : m.channels], [window.tr("Audio sample rate"), `${(m.rate / 1000).toFixed(3)} kHz`]]);
                        const flags = (f.readonly ? "R" : "") + (f.hidden ? "H" : "") + (f.kind === "folder" ? "D" : "A");
                        group(window.tr("File"), [[window.tr("Name"), f.name], [window.tr("Type"), window.typeOf(f)], [window.tr("Kind"), f.mime], [window.tr("Folder path"), f.folder], [window.tr("Size"), f.kind === "file" ? window.short(f.bytes) : ""], [window.tr("Date created"), f.created ? window.shortWhen(f.created) : ""], [window.tr("Date modified"), window.shortWhen(f.modified)], [window.tr("Attributes"), flags], [window.tr("Owner"), f.owner], [window.tr("Group"), f.group]]);
                        return rows;
                    }

                    delegate: Item {
                        id: detail

                        required property var modelData

                        width: details.width
                        height: modelData.head ? 26 : 20

                        Words {
                            id: headText

                            visible: Boolean(detail.modelData.head)
                            x: 7
                            anchors.bottom: parent.bottom
                            anchors.bottomMargin: 4
                            ui: window
                            color: window.sheet.group
                            text: detail.modelData.head ?? ""
                        }

                        Rectangle {
                            visible: headText.visible
                            x: headText.x + headText.implicitWidth + 6
                            anchors.verticalCenter: headText.verticalCenter
                            width: parent.width - x - 14
                            height: 1
                            color: window.sheet.line
                        }

                        Words {
                            visible: !headText.visible
                            x: 7
                            width: 112
                            anchors.verticalCenter: parent.verticalCenter
                            ui: window
                            text: detail.modelData.name ?? ""
                        }

                        Words {
                            visible: !headText.visible
                            x: 123
                            width: parent.width - 137
                            anchors.verticalCenter: parent.verticalCenter
                            ui: window
                            text: (detail.modelData.value ?? "").replace(/\s+/g, " ")
                        }
                    }
                }
            }

            // --- Previous versions, only when a snapshot has some ---
            Column {
                visible: window.tab === "older"
                x: page.x + 12
                y: page.y + 12
                width: page.width - 24
                spacing: 8

                Words {
                    width: parent.width
                    ui: window
                    wrapMode: Text.Wrap
                    text: window.tr("Previous versions come from the snapshots of the system.")
                }

                Rectangle {
                    width: parent.width
                    height: 300
                    color: window.sheet.field
                    border.color: window.sheet.edge

                    ListView {
                        id: versions

                        anchors.fill: parent
                        anchors.margins: 1
                        clip: true
                        currentIndex: 0
                        model: window.item?.older ?? []
                        ScrollBar.vertical: Bar { ui: window }

                        delegate: Rectangle {
                            id: version

                            required property var modelData
                            required property int index

                            width: versions.width
                            height: 24
                            color: versions.currentIndex === index ? (window.dark ? "#3d4f5c" : "#cce8ff") : "transparent"

                            Words {
                                x: 8
                                width: 130
                                anchors.verticalCenter: parent.verticalCenter
                                ui: window
                                text: window.item?.name ?? ""
                            }

                            Words {
                                x: 146
                                anchors.verticalCenter: parent.verticalCenter
                                ui: window
                                text: window.shortWhen(version.modelData.modified)
                            }

                            MouseArea {
                                anchors.fill: parent
                                onClicked: versions.currentIndex = version.index
                            }
                        }
                    }
                }

                PushButton {
                    anchors.right: parent.right
                    ui: window
                    text: window.tr("Open")
                    onClicked: Quickshell.execDetached(["gio", "open", window.item.older[versions.currentIndex].path])
                }
            }

            // --- OK, Cancel, Apply ---
            Row {
                anchors.right: parent.right
                anchors.rightMargin: 7
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 8
                spacing: 6

                PushButton {
                    ui: window
                    first: true
                    text: window.tr("OK")
                    onClicked: window.save(true)
                }

                PushButton {
                    ui: window
                    text: window.tr("Cancel")
                    onClicked: Qt.quit()
                }

                PushButton {
                    ui: window
                    enabled: window.dirty && !applier.running
                    text: window.tr("Apply")
                    onClicked: window.save(false)
                }
            }

            Menu {
                id: groups

                ui: window
            }

            AppList {
                id: chooser

                ui: window
                title: window.item?.ext ? window.tr("Select a default app for .%1 files").arg(window.item.ext) : window.tr("Select a default app for this kind of file")
                answer: window.tr("Set default")
                onPicked: app => {
                    setter.command = ["python3", window.helper, "default", window.item.path, app.id];
                    setter.running = true;
                }
            }

            Question {
                id: question

                ui: window
            }
        }

        component Etched: Item {
            width: parent?.width ?? 0
            height: 13

            Rectangle {
                y: 6
                width: parent.width
                height: 1
                color: window.sheet.line
            }
        }
    }
}
