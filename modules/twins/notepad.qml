//@ pragma AppId muda-notepad
//@ pragma ShellId muda-notepad
// SPDX-License-Identifier: GPL-3.0-or-later
// Notepad of Windows 11: tabs in the title row, File Edit View, status bar. Files are read and
// written by notepad/textfile.py, which keeps encoding, line ends and permissions.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import "kit"
import "notepad"

ShellRoot {
    IpcHandler {
        target: "twin"

        function open(files: string): void {
            const list = JSON.parse(files.slice(6));
            if (list.length)
                list.forEach(f => window.openFile(f));
            else
                window.newTab();
        }

        // For the test: what the window holds, without reading pixels
        function state(): string {
            return JSON.stringify(window.tabs.map(t => ({ name: t.name, path: t.path, changed: t.changed, encoding: t.encoding, eol: t.eol, length: t.area.length })));
        }
    }

    Frame {
        id: window

        property var tabs: []
        property int current: 0
        readonly property var tab: tabs[current] ?? null
        readonly property var area: tab?.area ?? null
        readonly property real zoom: tab?.zoom ?? 1
        readonly property string mono: Glyphs.monoFont
        readonly property color paper: Qt.alpha(dark ? "#272727" : "#fdfdfd", clear > 0 ? 0.35 : 1)
        readonly property color strip: Qt.alpha(dark ? "#2d2d2d" : "#f9f9f9", clear > 0 ? 0.35 : 1)
        readonly property alias options: options
        readonly property alias finder: finderProxy
        readonly property alias question: questionProxy

        QtObject {
            id: finderProxy

            readonly property string what: finderLoader.item?.what ?? ""
            function show(replace: bool): void {
                finderLoader.active = true;
                finderLoader.item.show(replace);
            }
            function next(step: int): bool {
                return finderLoader.item ? finderLoader.item.next(step) : false;
            }
        }

        QtObject {
            id: questionProxy

            readonly property var asked: questionLoader.item?.asked ?? null
            function ask(what: var): void {
                questionLoader.active = true;
                questionLoader.item.ask(what);
            }
        }

        function plainUrl(url: url): string {
            return decodeURIComponent(url.toString().replace(/^file:\/\//, ""));
        }

        function showSettings(): void {
            settingsLoader.active = true;
            settingsLoader.item.visible = true;
        }

        function newTab(): var {
            const t = page.createObject(pages, { ui: window });
            window.tabs = window.tabs.concat([t]);
            window.show(window.tabs.length - 1);
            return t;
        }

        function show(index: int): void {
            window.current = Math.max(0, Math.min(index, window.tabs.length - 1));
            window.area?.forceActiveFocus();
        }

        function openFile(path: string): void {
            const there = window.tabs.findIndex(t => t.path === path);
            if (there >= 0)
                return window.show(there);
            // An untouched empty tab takes the file, as in Windows
            const t = window.tab && !window.tab.path && !window.tab.changed && window.area.length === 0 ? window.tab : window.newTab();
            t.load(path);
        }

        function remember(path: string): void {
            options.recent = [path].concat(options.recent.filter(p => p !== path)).slice(0, 10);
            options.save();
        }

        function drop(t: var): void {
            const at = window.tabs.indexOf(t);
            window.tabs = window.tabs.filter(x => x !== t);
            t.destroy();
            if (!window.tabs.length)
                Qt.quit();
            else
                window.show(at < window.current ? window.current - 1 : window.current);
        }

        function closeTab(t: var): void {
            if (!t.changed)
                return window.drop(t);
            window.show(window.tabs.indexOf(t));
            question.ask({
                title: window.tr("Notepad"),
                body: window.tr("Do you want to save changes to %1?").arg(t.path || t.name),
                answers: [[window.tr("Save"), () => t.save(() => window.drop(t))], [window.tr("Don't save"), () => window.drop(t)], [window.tr("Cancel"), null]]
            });
        }

        // One question for each changed tab; Cancel keeps the window
        function closeAll(): void {
            const t = window.tabs.find(x => x.changed);
            if (!t)
                return Qt.quit();
            window.show(window.tabs.indexOf(t));
            question.ask({
                title: window.tr("Notepad"),
                body: window.tr("Do you want to save changes to %1?").arg(t.path || t.name),
                answers: [[window.tr("Save"), () => t.save(() => { window.drop(t); window.closeAll(); })], [window.tr("Don't save"), () => { window.drop(t); window.closeAll(); }], [window.tr("Cancel"), null]]
            });
        }

        function askOpen(): void {
            filesLoader.active = true;
            filesLoader.item.pick({ title: window.tr("Open"), many: true, filters: [window.tr("Text documents (*.txt)"), window.tr("All files (*)")], done: list => list.forEach(f => window.openFile(f)) });
        }

        function askPlace(t: var, then: var): void {
            filesLoader.active = true;
            filesLoader.item.pick({ title: window.tr("Save As"), save: true, filters: [window.tr("Text documents (*.txt)"), window.tr("All files (*)")], done: list => t.saveAs(list[0], then) });
        }

        function refuse(what: string): void {
            question.ask({ title: window.tr("Notepad"), body: what, answers: [[window.tr("OK"), null]] });
        }

        function printText(): void {
            if (printer.running)
                return;
            printer.text = window.area.text;
            printer.command = ["python3", "-I", Quickshell.shellPath("notepad/print.py"), window.tab.name, options.font || window.mono, String(options.size), window.dark ? "dark" : "light"];
            printer.stdinEnabled = true;
            printer.running = true;
        }

        function goTo(): void {
            question.ask({
                title: window.tr("Go to line"), prompt: window.tr("Line number"), value: String(window.tab.line),
                answers: [[window.tr("Go to"), v => window.tab.goTo(parseInt(v))], [window.tr("Cancel"), null]]
            });
        }

        function setZoom(value: real): void {
            window.tab.zoom = Math.max(0.1, Math.min(5, Math.round(value * 10) / 10));
        }

        function stamp(): void {
            const now = new Date();
            window.area.insert(window.area.cursorPosition, `${now.toLocaleTimeString(Qt.locale(), Locale.ShortFormat)} ${now.toLocaleDateString(Qt.locale(), Locale.ShortFormat)}`);
        }

        name: tab ? `${tab.changed ? "*" : ""}${tab.name} - ${tr("Notepad")}` : tr("Notepad")
        iconName: "kate"
        implicitWidth: 860
        implicitHeight: 600
        minimumSize: Qt.size(420, 240)
        titleHeight: 40
        plainTitle: false
        titleColor: dark ? "#202020" : "#e8e8e8"
        base: dark ? "#202020" : "#f3f3f3"
        askClose: closeAll

        Component.onCompleted: {
            const list = JSON.parse(Quickshell.env("MUDA_TWIN_FILES") || "[]");
            window.newTab();
            list.forEach(f => window.openFile(f));
        }

        FileView {
            id: optionsFile

            path: `${Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config"}/muda/notepad.json`
            blockLoading: true
            printErrors: false

            JsonAdapter {
                id: options

                property bool wrap: true
                property bool statusBar: true
                property string font: ""
                property int size: 11
                property list<string> recent: []

                function save(): void {
                    optionsFile.writeAdapter();
                }
            }
        }

        Loader {
            id: filesLoader

            active: false
            source: "kit/Files.qml"
        }

        // The print dialog, in a program of its own
        Process {
            id: printer

            property string text: ""
            property var code: null
            property var said: null

            // The end of the program and of its words come in any order
            function tell(): void {
                if (code === null || said === null)
                    return;
                if (code === 3)
                    window.refuse(window.tr("Printing needs the packages gtk4 and python-gobject."));
                else if (code)
                    window.refuse(window.tr("The text was not printed: %1").arg(said.trim().split("\n").pop()));
            }

            onStarted: {
                code = null;
                said = null;
                write(text);
                text = "";
                stdinEnabled = false;
            }
            stderr: StdioCollector {
                onStreamFinished: {
                    printer.said = this.text;
                    printer.tell();
                }
            }
            onExited: result => {
                printer.code = result;
                printer.tell();
            }
        }

        Component {
            id: page

            Page {}
        }

        // --- Tabs ---
        titleItems: [
            Image {
                x: 14
                anchors.verticalCenter: parent.verticalCenter
                width: 16
                height: 16
                sourceSize: Qt.size(48, 48)
                mipmap: true
                source: Quickshell.iconPath(window.iconName, true)
            },
            Row {
                id: tabRow

                readonly property real each: Math.min(240, (parent.width - 44 - 40) / Math.max(1, window.tabs.length))

                x: 44
                y: 8
                height: 32

                Repeater {
                    model: window.tabs

                    Item {
                        id: tabItem

                        required property var modelData
                        required property int index
                        readonly property bool current: index === window.current

                        width: tabRow.each
                        height: 32

                        Rectangle {
                            anchors.fill: parent
                            topLeftRadius: 8
                            topRightRadius: 8
                            color: tabItem.current ? window.strip : tabMouse.containsMouse ? window.hover : "transparent"
                        }

                        Rectangle {
                            visible: !tabItem.current && tabItem.index + 1 !== window.current
                            anchors.right: parent.right
                            y: 8
                            width: 1
                            height: 16
                            color: window.stroke
                        }

                        MouseArea {
                            id: tabMouse

                            anchors.fill: parent
                            hoverEnabled: true
                            acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                            onClicked: event => {
                                if (event.button === Qt.MiddleButton)
                                    window.closeTab(tabItem.modelData);
                                else
                                    window.show(tabItem.index);
                            }
                        }

                        Words {
                            x: 12
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width - 48
                            ui: window
                            color: tabItem.current ? window.text : window.dim
                            text: tabItem.modelData.name
                        }

                        Rectangle {
                            anchors.right: parent.right
                            anchors.rightMargin: 6
                            anchors.verticalCenter: parent.verticalCenter
                            width: 24
                            height: 24
                            radius: 4
                            color: crossMouse.containsMouse ? window.hover : "transparent"

                            Rectangle {     // not saved
                                visible: tabItem.modelData.changed && !crossMouse.containsMouse
                                anchors.centerIn: parent
                                width: 6
                                height: 6
                                radius: 3
                                color: window.dim
                            }

                            Icon {
                                visible: crossMouse.containsMouse || !tabItem.modelData.changed && (tabItem.current || tabMouse.containsMouse)
                                anchors.centerIn: parent
                                size: 10
                                name: "dismiss"
                                color: window.text
                            }

                            MouseArea {
                                id: crossMouse

                                anchors.fill: parent
                                hoverEnabled: true
                                onClicked: window.closeTab(tabItem.modelData)
                            }
                        }
                    }
                }

                IconButton {
                    width: 32
                    height: 28
                    ui: window
                    iconSize: 12
                    iconName: "add"
                    hint: window.tr("New tab")
                    onClicked: window.newTab()
                }
            }
        ]

        // --- File, Edit, View ---
        Rectangle {
            id: menuRow

            width: parent.width
            height: 40
            color: window.strip

            Row {
                x: 6
                y: 4

                IconButton {
                    ui: window
                    text: window.tr("File")
                    checked: fileMenu.visible
                    onClicked: fileMenu.popup(6, 38)

                    Menu {
                        id: fileMenu

                        parent: menuRow
                        ui: window
                        width: 270
                        entries: [
                            { text: window.tr("New tab"), key: "Ctrl+N", act: () => window.newTab() },
                            { text: window.tr("New window"), key: "Ctrl+Shift+N", act: () => window.newWindow() },
                            { text: window.tr("Open"), key: "Ctrl+O", act: () => window.askOpen() },
                            { text: window.tr("Recent"), off: !options.recent.length, act: () => recentMenu.popup(6, 38) },
                            { text: window.tr("Save"), key: "Ctrl+S", act: () => window.tab.save() },
                            { text: window.tr("Save as"), key: "Ctrl+Shift+S", act: () => window.askPlace(window.tab) },
                            { text: window.tr("Save all"), key: "Ctrl+Alt+S", act: () => window.saveAll() },
                            null,
                            { text: window.tr("Print"), key: "Ctrl+P", off: printer.running, act: () => window.printText() },
                            null,
                            { text: window.tr("Close tab"), key: "Ctrl+W", act: () => window.closeTab(window.tab) },
                            { text: window.tr("Close window"), key: "Ctrl+Shift+W", act: () => window.closeAll() },
                            { text: window.tr("Exit"), act: () => window.closeAll() }
                        ]
                    }

                    Menu {
                        id: recentMenu

                        parent: menuRow
                        ui: window
                        width: 340
                        entries: options.recent.map(p => ({ text: p.split("/").pop(), act: () => window.openFile(p) })).concat([null, { text: window.tr("Clear list"), act: () => { options.recent = []; options.save(); } }])
                    }
                }

                IconButton {
                    ui: window
                    text: window.tr("Edit")
                    checked: editMenu.visible
                    onClicked: editMenu.popup(x + 6, 38)

                    Menu {
                        id: editMenu

                        readonly property bool some: (window.area?.selectedText.length ?? 0) > 0

                        parent: menuRow
                        ui: window
                        width: 250
                        entries: [
                            { text: window.tr("Undo"), key: "Ctrl+Z", off: !window.area?.canUndo, act: () => window.area.undo() },
                            null,
                            { text: window.tr("Cut"), key: "Ctrl+X", off: !some, act: () => window.area.cut() },
                            { text: window.tr("Copy"), key: "Ctrl+C", off: !some, act: () => window.area.copy() },
                            { text: window.tr("Paste"), key: "Ctrl+V", off: !window.area?.canPaste, act: () => window.area.paste() },
                            { text: window.tr("Delete"), key: "Del", off: !some, act: () => window.area.remove(window.area.selectionStart, window.area.selectionEnd) },
                            null,
                            { text: window.tr("Find"), key: "Ctrl+F", act: () => window.finder.show(false) },
                            { text: window.tr("Find next"), key: "F3", off: !window.finder.what, act: () => window.finder.next(1) },
                            { text: window.tr("Find previous"), key: "Shift+F3", off: !window.finder.what, act: () => window.finder.next(-1) },
                            { text: window.tr("Replace"), key: "Ctrl+H", act: () => window.finder.show(true) },
                            { text: window.tr("Go to"), key: "Ctrl+G", act: () => window.goTo() },
                            null,
                            { text: window.tr("Select all"), key: "Ctrl+A", act: () => window.area.selectAll() },
                            { text: window.tr("Time/Date"), key: "F5", act: () => window.stamp() },
                            null,
                            { text: window.tr("Font"), act: () => window.showSettings() }
                        ]
                    }
                }

                IconButton {
                    ui: window
                    text: window.tr("View")
                    checked: viewMenu.visible
                    onClicked: viewMenu.popup(x + 6, 38)

                    Menu {
                        id: viewMenu

                        parent: menuRow
                        ui: window
                        width: 260
                        entries: [
                            { text: window.tr("Zoom in"), key: "Ctrl+Plus", act: () => window.setZoom(window.zoom + 0.1) },
                            { text: window.tr("Zoom out"), key: "Ctrl+Minus", act: () => window.setZoom(window.zoom - 0.1) },
                            { text: window.tr("Restore default zoom"), key: "Ctrl+0", act: () => window.setZoom(1) },
                            null,
                            { text: window.tr("Status bar"), checked: options.statusBar, act: () => { options.statusBar = !options.statusBar; options.save(); } },
                            { text: window.tr("Word wrap"), checked: options.wrap, act: () => { options.wrap = !options.wrap; options.save(); } }
                        ]
                    }
                }
            }

            IconButton {
                anchors.right: parent.right
                anchors.rightMargin: 6
                y: 4
                ui: window
                iconName: "settings"
                hint: window.tr("Settings")
                onClicked: window.showSettings()
            }

            Rectangle {
                anchors.bottom: parent.bottom
                width: parent.width
                height: 1
                color: window.line
            }
        }

        function saveAll(): void {
            const t = window.tabs.find(x => x.changed);
            if (t) {
                window.show(window.tabs.indexOf(t));
                t.save(() => window.saveAll());
            }
        }

        function newWindow(): void {
            Quickshell.execDetached({ command: ["qs", "-p", Quickshell.shellPath("notepad.qml")], environment: { MUDA_TWIN_FILES: "[]" } });
        }

        Item {
            id: pages

            anchors.top: menuRow.bottom
            anchors.bottom: statusBar.top
            width: parent.width

            Rectangle {
                anchors.fill: parent
                color: window.paper
            }
        }

        DropArea {
            anchors.fill: pages
            onDropped: event => {
                if (!event.hasUrls)
                    return;
                event.urls.forEach(u => window.openFile(window.plainUrl(u)));
                event.accept();
            }
        }

        Loader {
            id: finderLoader

            active: false
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: menuRow.bottom
            anchors.topMargin: 8
            sourceComponent: Finder {
                ui: window
            }
        }

        // --- Status bar ---
        Rectangle {
            id: statusBar

            anchors.bottom: parent.bottom
            width: parent.width
            height: options.statusBar ? 28 : 0
            clip: true
            color: window.strip

            Rectangle {
                width: parent.width
                height: 1
                color: window.line
            }

            component Cell: Item {
                id: cell

                property string text: ""
                signal clicked

                height: 28

                Rectangle {
                    visible: cell.x > 0
                    y: 6
                    width: 1
                    height: 16
                    color: window.stroke
                }

                Words {
                    x: 12
                    anchors.verticalCenter: parent.verticalCenter
                    ui: window
                    color: window.dim
                    text: cell.text
                }

                MouseArea {
                    anchors.fill: parent
                    onClicked: cell.clicked()
                }
            }

            Cell {
                x: 0
                width: 120
                text: window.tr("Ln %1, Col %2").arg(window.tab?.line ?? 1).arg(window.tab?.column ?? 1)
                onClicked: window.goTo()
            }

            Cell {
                x: 120
                width: 200
                visible: parent.width > 600
                text: (window.area?.selectedText.length ?? 0) > 0 ? window.tr("%1 of %2 characters").arg(window.area.selectedText.length).arg(window.area.length) : window.tr("%1 characters").arg(window.area?.length ?? 0)
            }

            Cell {
                x: parent.width - 360
                width: 70
                text: `${Math.round(window.zoom * 100)}%`
                onClicked: window.setZoom(1)
            }

            Cell {
                x: parent.width - 290
                width: 150
                text: ({ LF: "Unix (LF)", CRLF: "Windows (CRLF)", CR: "Macintosh (CR)" })[window.tab?.eol ?? "LF"]
                onClicked: eolMenu.popup(x, 0)
            }

            Cell {
                x: parent.width - 140
                width: 140
                text: window.tab?.encoding ?? "UTF-8"
                onClicked: encodingMenu.popup(x, 0)
            }

            Menu {
                id: eolMenu

                y: -implicitHeight - 4
                ui: window
                entries: [["LF", "Unix (LF)"], ["CRLF", "Windows (CRLF)"], ["CR", "Macintosh (CR)"]].map(e => ({ text: e[1], checked: window.tab?.eol === e[0], act: () => window.tab.setForm(window.tab.encoding, e[0]) }))
                function popup(px: real, py: real): void {
                    x = Math.min(px, parent.width - width - 4);
                    y = -implicitHeight - 4;
                    open();
                }
            }

            Menu {
                id: encodingMenu

                ui: window
                entries: ["ANSI", "UTF-16 LE", "UTF-16 BE", "UTF-8", "UTF-8 with BOM"].map(e => ({ text: e, checked: window.tab?.encoding === e, act: () => window.tab.setForm(e, window.tab.eol) }))
                function popup(px: real, py: real): void {
                    x = Math.min(px, parent.width - width - 4);
                    y = -implicitHeight - 4;
                    open();
                }
            }
        }

        Loader {
            id: settingsLoader

            active: false
            anchors.fill: parent
            sourceComponent: Settings {
                ui: window
            }
        }

        Loader {
            id: questionLoader

            active: false
            anchors.fill: parent
            sourceComponent: Question {
                ui: window
                onAskedChanged: {
                    if (!asked)
                        window.area?.forceActiveFocus();
                }
            }
        }

        component Keys2: Shortcut {
            enabled: (questionLoader.item?.asked ?? null) === null
        }

        Keys2 { sequences: ["Ctrl+N", "Ctrl+T"]; onActivated: window.newTab() }
        Keys2 { sequence: "Ctrl+Shift+N"; onActivated: window.newWindow() }
        Keys2 { sequence: "Ctrl+O"; onActivated: window.askOpen() }
        Keys2 { sequence: "Ctrl+S"; onActivated: window.tab.save() }
        Keys2 { sequence: "Ctrl+Shift+S"; onActivated: window.askPlace(window.tab) }
        Keys2 { sequence: "Ctrl+Alt+S"; onActivated: window.saveAll() }
        Keys2 { sequence: "Ctrl+W"; onActivated: window.closeTab(window.tab) }
        Keys2 { sequence: "Ctrl+Shift+W"; onActivated: window.closeAll() }
        Keys2 { sequence: "Ctrl+Tab"; onActivated: window.show((window.current + 1) % window.tabs.length) }
        Keys2 { sequence: "Ctrl+Shift+Tab"; onActivated: window.show((window.current + window.tabs.length - 1) % window.tabs.length) }
        Keys2 { sequence: "Ctrl+F"; onActivated: window.finder.show(false) }
        Keys2 { sequence: "Ctrl+H"; onActivated: window.finder.show(true) }
        Keys2 { sequence: "F3"; onActivated: window.finder.what ? window.finder.next(1) : window.finder.show(false) }
        Keys2 { sequence: "Shift+F3"; onActivated: window.finder.next(-1) }
        Keys2 { sequence: "Ctrl+G"; onActivated: window.goTo() }
        Keys2 { sequence: "Ctrl+P"; onActivated: window.printText() }
        Keys2 { sequence: "F5"; onActivated: window.stamp() }
        Keys2 { sequences: ["Ctrl++", "Ctrl+="]; onActivated: window.setZoom(window.zoom + 0.1) }
        Keys2 { sequence: "Ctrl+-"; onActivated: window.setZoom(window.zoom - 0.1) }
        Keys2 { sequence: "Ctrl+0"; onActivated: window.setZoom(1) }
    }
}
