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
        property int draftsOnTheWay: 0
        property bool leaving: false
        readonly property var tab: tabs[current] ?? null
        readonly property var area: tab?.area ?? null
        readonly property real zoom: tab?.zoom ?? 1
        readonly property string mono: Glyphs.monoFont
        readonly property color paper: Qt.alpha(look.shade("content", "#272727", "#fdfdfd"), clear > 0 ? 0.35 : 1)
        readonly property color strip: Qt.alpha(look.shade("card", "#2d2d2d", "#f9f9f9"), clear > 0 ? 0.35 : 1)
        readonly property alias options: options
        readonly property bool picked: (area?.selectedText.length ?? 0) > 0

        readonly property var fileActs: [
            { text: tr("New tab"), key: "Ctrl+N", keys: ["Ctrl+N", "Ctrl+T"], act: () => newTab() },
            { text: tr("New window"), key: "Ctrl+Shift+N", keys: ["Ctrl+Shift+N"], act: () => newWindow() },
            { text: tr("Open"), key: "Ctrl+O", keys: ["Ctrl+O"], act: () => askOpen() },
            { text: tr("Recent"), off: !options.recent.length, act: () => recentMenu.popup(6, 38) },
            { text: tr("Save"), key: "Ctrl+S", keys: ["Ctrl+S"], act: () => tab.save() },
            { text: tr("Save as"), key: "Ctrl+Shift+S", keys: ["Ctrl+Shift+S"], act: () => askPlace(tab) },
            { text: tr("Save all"), key: "Ctrl+Alt+S", keys: ["Ctrl+Alt+S"], act: () => saveAll() },
            null,
            { text: tr("Print"), key: "Ctrl+P", keys: ["Ctrl+P"], off: printer.busy, act: () => printText() },
            null,
            { text: tr("Close tab"), key: "Ctrl+W", keys: ["Ctrl+W"], act: () => closeTab(tab) },
            { text: tr("Close window"), key: "Ctrl+Shift+W", keys: ["Ctrl+Shift+W"], act: () => closeAll() },
            { text: tr("Exit"), act: () => closeAll() }
        ]
        readonly property var textActs: [
            { text: tr("Undo"), key: "Ctrl+Z", off: !area?.canUndo, act: () => area.undo() },
            null,
            { text: tr("Cut"), key: "Ctrl+X", off: !picked, act: () => area.cut() },
            { text: tr("Copy"), key: "Ctrl+C", off: !picked, act: () => area.copy() },
            { text: tr("Paste"), key: "Ctrl+V", off: !area?.canPaste, act: () => area.paste() },
            { text: tr("Delete"), key: "Del", off: !picked, act: () => area.remove(area.selectionStart, area.selectionEnd) }
        ]
        readonly property var allOfIt: ({ text: tr("Select all"), key: "Ctrl+A", act: () => area.selectAll() })
        readonly property var editActs: [
            ...textActs,
            null,
            { text: tr("Find"), key: "Ctrl+F", keys: ["Ctrl+F"], act: () => finder.show(false) },
            { text: tr("Find next"), key: "F3", off: !finder.what, act: () => finder.next(1) },
            { text: tr("Find previous"), key: "Shift+F3", keys: ["Shift+F3"], off: !finder.what, act: () => finder.next(-1) },
            { text: tr("Replace"), key: "Ctrl+H", keys: ["Ctrl+H"], act: () => finder.show(true) },
            { text: tr("Go to"), key: "Ctrl+G", keys: ["Ctrl+G"], act: () => goTo() },
            null,
            allOfIt,
            { text: tr("Time/Date"), key: "F5", keys: ["F5"], act: () => stamp() },
            null,
            { text: tr("Font"), act: () => showSettings() }
        ]
        readonly property var viewActs: [
            { text: tr("Zoom in"), key: "Ctrl+Plus", keys: ["Ctrl++", "Ctrl+="], act: () => setZoom(zoom + 0.1) },
            { text: tr("Zoom out"), key: "Ctrl+Minus", keys: ["Ctrl+-"], act: () => setZoom(zoom - 0.1) },
            { text: tr("Restore default zoom"), key: "Ctrl+0", keys: ["Ctrl+0"], act: () => setZoom(1) },
            null,
            { text: tr("Status bar"), checked: options.statusBar, act: () => set("statusBar", !options.statusBar) },
            { text: tr("Word wrap"), checked: options.wrap, act: () => set("wrap", !options.wrap) }
        ]
        readonly property var keyed: [...fileActs, ...editActs, ...viewActs, ...otherActs].filter(a => a?.keys)
        readonly property var eols: ({ LF: "Unix (LF)", CRLF: "Windows (CRLF)", CR: "Macintosh (CR)" })
        readonly property var otherActs: [
            { keys: ["F3"], act: () => finder.what ? finder.next(1) : finder.show(false) },
            { keys: ["Ctrl+Tab"], act: () => show((current + 1) % tabs.length) },
            { keys: ["Ctrl+Shift+Tab"], act: () => show((current + tabs.length - 1) % tabs.length) }
        ]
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

        function set(option: string, value: var): void {
            options[option] = value;
            optionsFile.writeAdapter();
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
            if (settingsLoader.item)
                settingsLoader.item.visible = false;
            window.area?.forceActiveFocus();
        }

        function openFile(path: string): void {
            const there = window.tabs.findIndex(t => t.path === path);
            if (there >= 0)
                return window.show(there);
            window.emptyTab().load(path);
        }

        // An untouched empty tab takes the file, as in Windows
        function emptyTab(): var {
            return window.tab && !window.tab.path && !window.tab.changed && window.area.length === 0 ? window.tab : window.newTab();
        }

        function keepDraft(name: string, draft: var): void {
            window.tellDrafts(["keep", name], null, JSON.stringify(draft));
        }

        function forgetDraft(name: string): void {
            window.tellDrafts(["forget", name], null, "");
        }

        function tellDrafts(args: var, done: var, input: string): void {
            window.draftsOnTheWay++;
            drafts.call(args, said => {
                window.draftsOnTheWay--;
                if (!said.ok)
                    console.warn(`notepad/drafts.py ${args[0]}: ${said.error}`);
                done?.(said);
                if (window.leaving)
                    window.leave();
            }, null, input);
        }

        function leave(): void {
            window.leaving = true;
            if (window.draftsOnTheWay === 0)
                Qt.quit();
        }

        function remember(path: string): void {
            window.set("recent", [path].concat(options.recent.filter(p => p !== path)).slice(0, 10));
        }

        function drop(t: var): void {
            const at = window.tabs.indexOf(t);
            t.forgetDraft();
            window.tabs = window.tabs.filter(x => x !== t);
            t.destroy();
            if (!window.tabs.length)
                window.leave();
            else
                window.show(at < window.current ? window.current - 1 : window.current);
        }

        function closeTab(t: var): void {
            window.askToKeep(t, () => window.drop(t));
        }

        // One question for each changed tab; Cancel keeps the window
        function closeAll(): void {
            const t = window.tabs.find(x => x.changed);
            if (!t)
                return window.leave();
            window.askToKeep(t, () => {
                window.drop(t);
                window.closeAll();
            });
        }

        function askToKeep(t: var, then: var): void {
            if (t.writing) {
                t.afterWriting = () => {
                    if (window.tabs.includes(t))
                        window.askToKeep(t, then);
                };
                return;
            }
            if (!t.changed)
                return then();
            window.show(window.tabs.indexOf(t));
            question.ask({
                title: window.tr("Notepad"),
                body: window.tr("Do you want to save changes to %1?").arg(t.path || t.name),
                answers: [[window.tr("Save"), () => t.save(then)], [window.tr("Don't save"), then], [window.tr("Cancel"), null]]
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
            if (printer.busy)
                return;
            printer.call([window.tab.name, options.font || window.mono, String(options.size), window.dark ? "dark" : "light"], said => {
                if (said.code === 3)
                    window.refuse(window.tr("Printing needs the packages gtk4 and python-gobject."));
                else if (!said.ok)
                    window.refuse(window.tr("The text was not printed: %1").arg(said.error));
            }, null, window.area.text);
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
        appId: "muda-notepad"
        iconName: "kate"
        zooms: false
        implicitWidth: 860
        implicitHeight: 600
        minimumSize: Qt.size(420, 240)
        titleHeight: 40
        plainTitle: false
        titleColor: look.shade("base", "#202020", "#e8e8e8")
        askClose: closeAll

        Component.onCompleted: {
            const list = JSON.parse(Quickshell.env("MUDA_TWIN_FILES") || "[]");
            window.newTab();
            window.tellDrafts(["claim", String(Quickshell.processId)], said => {
                (said.drafts ?? []).forEach(d => window.emptyTab().restore(d));
                list.forEach(f => window.openFile(f));
            }, "");
        }

        Helper {
            id: drafts

            script: Qt.resolvedUrl("notepad/drafts.py")
            python: ["python3", "-I"]
            repeats: true
            limit: 10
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
            }
        }

        Loader {
            id: filesLoader

            active: false
            source: "kit/Files.qml"
        }

        // The print dialog, in a program of its own
        Helper {
            id: printer

            script: Qt.resolvedUrl("notepad/print.py")
            python: ["python3", "-I"]
            text: true
        }

        Component {
            id: page

            Page {}
        }

        // --- Tabs ---
        titleItems: [
            ProgramPicture {
                visible: window.titled
                x: 14
                anchors.verticalCenter: parent.verticalCenter
                source: window.picture
                grey: window.look.dots
            },
            Row {
                id: tabRow

                enabled: window.question.asked === null
                readonly property real each: Math.min(240, (parent.width - x - 40) / Math.max(1, window.tabs.length))

                x: window.titled ? 44 : 12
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

                Repeater {
                    model: [
                        { text: window.tr("File"), width: 270, entries: () => window.fileActs },
                        { text: window.tr("Edit"), width: 250, entries: () => window.editActs },
                        { text: window.tr("View"), width: 260, entries: () => window.viewActs }
                    ]

                    IconButton {
                        id: head

                        required property var modelData

                        ui: window
                        text: modelData.text
                        checked: menu.visible
                        onClicked: menu.popup(x + 6, 38)

                        Menu {
                            id: menu

                            parent: menuRow
                            ui: window
                            width: head.modelData.width
                            entries: head.modelData.entries()
                        }
                    }
                }
            }

            Menu {
                id: recentMenu

                ui: window
                width: 340
                entries: options.recent.map(p => ({ text: p.split("/").pop(), act: () => window.openFile(p) })).concat([null, { text: window.tr("Clear list"), act: () => window.set("recent", []) }])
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
            Quickshell.execDetached({ command: ["qs", "--no-detailed-logs", "-p", Quickshell.shellPath("notepad.qml")], environment: { MUDA_TWIN_FILES: "[]" } });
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
                text: window.eols[window.tab?.eol ?? "LF"]
                onClicked: eolMenu.show(this)
            }

            Cell {
                x: parent.width - 140
                width: 140
                text: window.tab?.encoding ?? "UTF-8"
                onClicked: encodingMenu.show(this)
            }

            component FormMenu: Menu {
                ui: window
                y: -implicitHeight - 4

                function show(from: Item): void {
                    x = Math.min(from.x, statusBar.width - width - 4);
                    open();
                }
            }

            FormMenu {
                id: eolMenu

                entries: Object.entries(window.eols).map(([eol, text]) => ({ text, checked: window.tab?.eol === eol, act: () => window.tab.setForm(window.tab.encoding, eol) }))
            }

            FormMenu {
                id: encodingMenu

                entries: ["ANSI", "UTF-16 LE", "UTF-16 BE", "UTF-8", "UTF-8 with BOM"].map(e => ({ text: e, checked: window.tab?.encoding === e, act: () => window.tab.setForm(e, window.tab.eol) }))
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

        Instantiator {
            model: window.keyed.length

            Shortcut {
                required property int index
                readonly property var entry: window.keyed[index]

                sequences: entry.keys
                enabled: window.question.asked === null && !settingsLoader.item?.visible
                onActivated: entry.act()
            }
        }
    }
}
