// SPDX-License-Identifier: GPL-3.0-or-later
//@ pragma AppId muda-filetools
// One window for all tools of the right click menu: rename, picture, pdf, media, archive, pack, using.
// It only asks; filetools.py does the work, also after this window is gone.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import Quickshell
import Quickshell.Io

FloatingWindow {
    id: root

    readonly property string tool: Quickshell.env("MUDA_TOOL") || "rename"
    property var files: JSON.parse(Quickshell.env("MUDA_TOOL_FILES") || "[]")
    readonly property bool several: root.files.length > 1
    readonly property string first: String(root.files[0] ?? "").split("/").pop()
    property string error: ""
    property var facts: []

    function tr(text: string): string {
        return text;
    }

    // One question after the other; a newer preview replaces one that still runs
    function ask(verb: string, what: var, done: var): void {
        const call = caller.createObject(root, { verb, what: Object.assign({ files: root.files }, what), done });
        call.running = true;
    }

    // Hands the work over and goes
    function work(verb: string, what: var): void {
        root.error = "";
        root.ask(verb, what, answer => {
            if (answer.ok)
                Qt.quit();
        });
    }

    function pagesText(count: int): string {
        return count === 0 ? root.tr("Pages") : count === 1 ? root.tr("1 page") : root.tr("%1 pages").arg(count);
    }

    function sizeText(bytes: real): string {
        return Qt.locale().formattedDataSize(bytes, 1);
    }

    title: ({
        rename: tr("Rename several"), picture: tr("Change pictures"), pdf: tr("PDF"), media: tr("Films and sound"),
        archive: root.first, pack: tr("Pack"), using: tr("What is using this?")
    })[root.tool]
    color: Qt.alpha(look.base, 1 - look.clear)
    surfaceFormat.opaque: false
    implicitWidth: ["rename", "archive"].includes(root.tool) ? 780 : 600
    implicitHeight: ({ rename: 640, picture: 560, pdf: 520, media: 600, archive: 600, pack: 440, using: 480 })[root.tool]
    minimumSize: Qt.size(480, 380)
    onClosed: Qt.quit()

    Look {
        id: look
    }

    Component {
        id: caller

        Process {
            id: call

            property string verb
            property var what
            property var done
            property bool answered: false

            command: ["python3", "-B", Qt.resolvedUrl("filetools.py").toString().replace(/^file:\/\//, ""), verb]
            stdinEnabled: true
            onStarted: write(JSON.stringify(what) + "\n")
            stdout: SplitParser {
                onRead: line => {
                    call.answered = true;
                    const answer = JSON.parse(line);
                    root.error = answer.error ?? "";
                    call.done?.(answer);
                }
            }
            onExited: { // qmllint disable signal-handler-parameters
                if (!call.answered)
                    root.error = root.tr("That did not work");
                call.destroy();
            }
        }
    }

    Component.onCompleted: if (["pdf", "media"].includes(root.tool)) root.ask("facts", { deep: root.tool }, a => root.facts = a.items ?? [])

    Shortcut {
        sequence: "Escape"
        onActivated: Qt.quit()
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: look.shape.margin
        spacing: look.borders ? 12 : 16

        // Windows has the title in the frame
        Text {
            visible: !look.ownTitle
            Layout.fillWidth: true
            text: root.title
            textFormat: Text.PlainText
            elide: Text.ElideMiddle
            color: look.text
            font.family: look.titleFont
            font.pixelSize: look.dots ? 34 : 26
            font.weight: look.dots ? Font.Black : Font.Medium
        }

        Word {
            visible: !["rename", "archive"].includes(root.tool)
            Layout.fillWidth: true
            soft: true
            text: root.several ? root.tr("%1 files").arg(root.files.length) : root.first
        }

        Loader {
            Layout.fillWidth: true
            Layout.fillHeight: true
            sourceComponent: ({ rename: renameTool, picture: pictureTool, pdf: pdfTool, media: mediaTool, archive: archiveTool, pack: packTool, using: usingTool })[root.tool]
        }
    }

    // --- Parts ---

    component Word: Text {
        property bool soft: false

        textFormat: Text.PlainText
        elide: Text.ElideRight
        color: soft ? look.dim : look.text
        font.family: look.font
        font.pixelSize: look.shape.text
    }

    component Head: Word {
        soft: !look.borders
        font.family: look.labelFont
        font.pixelSize: look.dots ? 11 : look.shape.text
        font.weight: look.borders ? Font.DemiBold : Font.Normal
        font.capitalization: look.dots ? Font.AllUppercase : Font.MixedCase
        font.letterSpacing: look.dots ? 1.4 : 0
    }

    component Push: Rectangle {
        id: push

        property string text: ""
        property bool main: false
        property bool usable: true

        signal clicked()

        implicitWidth: Math.max(look.borders ? 96 : 84, pushText.implicitWidth + 32)
        implicitHeight: look.shape.control
        radius: look.borders ? 4 : height / 2
        activeFocusOnTab: push.usable
        color: !push.usable ? look.control : push.main ? (pushMouse.containsMouse ? Qt.darker(look.accentColor, 1.12) : look.accentColor) : pushMouse.containsMouse ? look.cardHover : look.control
        border.width: push.activeFocus ? 2 : look.borders && !(push.main && push.usable) ? 1 : 0
        border.color: push.activeFocus ? look.text : look.stroke
        Keys.onReturnPressed: if (push.usable) push.clicked()
        Keys.onSpacePressed: if (push.usable) push.clicked()

        Word {
            id: pushText

            anchors.centerIn: parent
            text: push.text
            color: !push.usable ? look.dim : push.main ? look.accentInk : look.text
        }

        MouseArea {
            id: pushMouse

            anchors.fill: parent
            hoverEnabled: true
            enabled: push.usable
            onClicked: push.clicked()
        }
    }

    component Entry: Rectangle {
        id: entry

        property alias text: input.text
        property string hint: ""
        property bool secret: false

        signal accepted()

        function take(): void {
            input.forceActiveFocus();
        }

        implicitWidth: 180
        implicitHeight: look.shape.control
        radius: look.shape.field
        color: look.control
        border.width: look.borders ? 1 : input.activeFocus ? 1 : 0
        border.color: input.activeFocus && !look.borders ? look.mark : look.stroke
        clip: true

        // Windows marks the field in use with a line below
        Rectangle {
            visible: look.borders && input.activeFocus
            anchors.bottom: parent.bottom
            width: parent.width
            height: 2
            color: look.accentColor
        }

        TextInput {
            id: input

            anchors.fill: parent
            anchors.leftMargin: 12
            anchors.rightMargin: 12
            verticalAlignment: TextInput.AlignVCenter
            activeFocusOnTab: true
            selectByMouse: true
            clip: true
            color: look.text
            selectionColor: look.accentColor
            selectedTextColor: look.accentInk
            echoMode: entry.secret ? TextInput.Password : TextInput.Normal
            font.family: look.font
            font.pixelSize: look.shape.text
            onAccepted: entry.accepted()

            Word {
                visible: input.text === ""
                anchors.fill: parent
                verticalAlignment: Text.AlignVCenter
                soft: true
                text: entry.hint
            }
        }
    }

    // One of several: pills, or buttons side by side in windows
    component Choice: Flow {
        id: choice

        property var names: []
        property int chosen: 0

        spacing: look.borders ? 4 : 6

        Repeater {
            model: choice.names

            Rectangle {
                id: one

                required property string modelData
                required property int index
                readonly property bool on: choice.chosen === one.index

                width: oneText.implicitWidth + 26
                height: look.borders ? 30 : 34
                radius: look.borders ? 4 : height / 2
                activeFocusOnTab: true
                color: one.on ? look.accentColor : oneMouse.containsMouse ? look.cardHover : look.control
                border.width: one.activeFocus ? 2 : look.borders && !one.on ? 1 : 0
                border.color: one.activeFocus ? look.text : look.stroke
                Keys.onSpacePressed: choice.chosen = one.index
                Keys.onReturnPressed: choice.chosen = one.index

                Word {
                    id: oneText

                    anchors.centerIn: parent
                    text: one.modelData
                    color: one.on ? look.accentInk : look.text
                }

                MouseArea {
                    id: oneMouse

                    anchors.fill: parent
                    hoverEnabled: true
                    onClicked: choice.chosen = one.index
                }
            }
        }
    }

    component Tick: Row {
        id: tick

        property string text: ""
        property bool on: false

        spacing: 10
        activeFocusOnTab: true
        Keys.onSpacePressed: tick.on = !tick.on

        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: 20
            height: 20
            radius: look.borders ? 4 : 10
            color: tick.on ? look.accentColor : "transparent"
            border.width: tick.on ? 0 : 1
            border.color: tick.activeFocus ? look.text : look.dim

            Rectangle {
                visible: tick.on && !look.borders
                anchors.centerIn: parent
                width: 8
                height: 8
                radius: 4
                color: look.dots ? look.mark : look.accentInk
            }

            Image {
                visible: tick.on && look.borders
                anchors.centerIn: parent
                width: 12
                height: 12
                sourceSize: Qt.size(24, 24)
                source: look.dark ? "icons/check-black.svg" : "icons/check-white.svg"
            }

            TapHandler {
                onTapped: tick.on = !tick.on
            }
        }

        Word {
            anchors.verticalCenter: parent.verticalCenter
            text: tick.text

            TapHandler {
                onTapped: tick.on = !tick.on
            }
        }
    }

    component Card: Rectangle {
        color: look.card
        radius: look.shape.card
        border.width: look.borders ? 1 : 0
        border.color: look.stroke
    }

    component Group: ColumnLayout {
        property alias name: groupName.text

        Layout.fillWidth: true
        spacing: 8

        Head {
            id: groupName
        }
    }

    // What went wrong on the left, the buttons on the right
    component Foot: RowLayout {
        id: foot

        property string note: ""
        property string go: ""
        property bool ready: true
        default property alias more: moreRow.data

        signal done()

        Layout.fillWidth: true
        spacing: 8

        Word {
            Layout.fillWidth: true
            text: root.error || foot.note
            color: root.error ? look.bad : look.dim
            wrapMode: Text.Wrap
            maximumLineCount: 2
        }

        Row {
            id: moreRow

            spacing: 8
        }

        Push {
            visible: foot.go !== ""
            main: true
            usable: foot.ready
            text: foot.go
            onClicked: foot.done()
        }
    }

    component Rows: ListView {
        id: rows

        clip: true
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: ScrollBar {
            policy: rows.contentHeight > rows.height ? ScrollBar.AsNeeded : ScrollBar.AlwaysOff
        }
    }

    // --- Rename ---

    Component {
        id: renameTool

        ColumnLayout {
            id: rename

            property var items: []
            property int changes: 0
            property int problems: 0
            readonly property var rule: ({
                    way: way.chosen === 1 ? "pattern" : "replace",
                    find: find.text, put: way.chosen === 1 ? pattern.text : put.text, regex: regex.on, exact: exact.on,
                    start: Number(start.text) || 1, caps: ["", "lower", "upper", "title", "first"][caps.chosen], part: ["name", "ending", "both"][part.chosen]
                })

            spacing: 12
            onRuleChanged: later.restart()
            Component.onCompleted: find.take()

            Timer {
                id: later

                property int turn: 0

                interval: 60
                running: true
                onTriggered: {
                    const mine = ++later.turn;
                    root.ask("preview", { rule: rename.rule }, a => {
                        if (mine !== later.turn || !a.ok)
                            return;
                        rename.items = a.items;
                        rename.changes = a.changes;
                        rename.problems = a.problems;
                    });
                }
            }

            RowLayout {
                spacing: 12

                Choice {
                    id: way

                    Layout.preferredWidth: 260
                    names: [root.tr("Find and replace"), root.tr("New names")]
                }

                Entry {
                    id: find

                    visible: way.chosen === 0
                    Layout.fillWidth: true
                    hint: root.tr("Find")
                }

                Entry {
                    id: put

                    visible: way.chosen === 0
                    Layout.fillWidth: true
                    hint: root.tr("Replace with")
                }

                Entry {
                    id: pattern

                    visible: way.chosen === 1
                    Layout.fillWidth: true
                    hint: root.tr("Holiday ###, or {date} {name}")
                }

                Entry {
                    id: start

                    visible: way.chosen === 1
                    implicitWidth: 90
                    hint: root.tr("From 1")
                }
            }

            RowLayout {
                spacing: 20

                Tick {
                    id: exact

                    visible: way.chosen === 0
                    text: root.tr("Match capitals")
                }

                Tick {
                    id: regex

                    visible: way.chosen === 0
                    text: root.tr("Regular expression")
                }

                Choice {
                    id: part

                    visible: way.chosen === 0
                    Layout.fillWidth: true
                    names: [root.tr("Name"), root.tr("Ending"), root.tr("Both")]
                }
            }

            RowLayout {
                spacing: 12

                Head {
                    text: root.tr("Letters")
                }

                Choice {
                    id: caps

                    Layout.fillWidth: true
                    names: [root.tr("As they are"), root.tr("all small"), root.tr("ALL BIG"), root.tr("Every Word"), root.tr("First letter")]
                }
            }

            Card {
                Layout.fillWidth: true
                Layout.fillHeight: true

                Rows {
                    anchors.fill: parent
                    anchors.margins: 8
                    model: rename.items

                    delegate: Item {
                        id: line

                        required property var modelData
                        readonly property bool changed: line.modelData.to !== line.modelData.name

                        width: ListView.view.width
                        height: 34

                        Word {
                            x: 12
                            width: parent.width / 2 - 24
                            anchors.verticalCenter: parent.verticalCenter
                            text: line.modelData.name
                            soft: line.changed
                            elide: Text.ElideMiddle
                        }

                        Word {
                            x: parent.width / 2
                            width: parent.width / 2 - 12
                            anchors.verticalCenter: parent.verticalCenter
                            text: line.modelData.problem ? `${line.modelData.to || "–"} · ${root.tr(line.modelData.problem)}` : line.changed ? line.modelData.to : ""
                            color: line.modelData.problem ? look.bad : look.text
                            elide: Text.ElideMiddle
                            font.weight: Font.DemiBold
                        }
                    }
                }
            }

            Foot {
                note: rename.problems > 0 ? root.tr("%1 names do not work yet").arg(rename.problems) : root.tr("%1 of %2 get a new name").arg(rename.changes).arg(root.files.length)
                go: root.tr("Rename")
                ready: rename.changes > 0 && rename.problems === 0
                onDone: root.ask("rename", { rule: rename.rule }, a => {
                    if (!a.ok)
                        return;
                    root.files = a.files;
                    find.text = put.text = pattern.text = "";
                    caps.chosen = 0;
                    undo.visible = true;
                    later.restart();
                })

                Push {
                    id: undo

                    visible: false
                    text: root.tr("Undo")
                    onClicked: root.ask("undo", {}, a => {
                        if (!a.ok)
                            return;
                        root.files = a.files;
                        undo.visible = false;
                        later.restart();
                    })
                }

                Push {
                    text: root.tr("Close")
                    onClicked: Qt.quit()
                }
            }
        }
    }

    // --- Pictures ---

    Component {
        id: pictureTool

        ColumnLayout {
            spacing: 16

            Group {
                name: root.tr("Size")

                Choice {
                    id: side

                    Layout.fillWidth: true
                    names: [root.tr("As it is"), root.tr("Small 854"), root.tr("Medium 1366"), root.tr("Large 1920"), root.tr("4K 3840"), root.tr("Half")]
                }
            }

            Group {
                name: root.tr("Format")

                Choice {
                    id: format

                    Layout.fillWidth: true
                    names: [root.tr("Same"), "JPEG", "PNG", "WebP", "AVIF", "HEIC"]
                }
            }

            Group {
                name: root.tr("Turn")

                Choice {
                    id: turn

                    Layout.fillWidth: true
                    names: [root.tr("No"), root.tr("Right"), root.tr("Upside down"), root.tr("Left")]
                }
            }

            Group {
                name: root.tr("Quality")

                Choice {
                    id: quality

                    Layout.fillWidth: true
                    chosen: 1
                    names: [root.tr("Small file"), root.tr("Good"), root.tr("Best")]
                }
            }

            Tick {
                id: clean

                text: root.tr("Remove place, camera and date")
            }

            Item {
                Layout.fillHeight: true
            }

            Foot {
                note: root.tr("The original files stay as they are")
                go: root.tr("Save copies")
                onDone: root.work("pictures", {
                    format: ["", "jpg", "png", "webp", "avif", "heic"][format.chosen], turn: turn.chosen * 90, quality: [60, 80, 94][quality.chosen], clean: clean.on,
                    size: side.chosen === 5 ? { percent: 50 } : side.chosen > 0 ? { side: [0, 854, 1366, 1920, 3840][side.chosen] } : {}
                })
            }
        }
    }

    // --- PDF ---

    Component {
        id: pdfTool

        ColumnLayout {
            id: pdf

            readonly property var ways: root.several ? ["join", "split", "smaller"] : ["split", "smaller"]
            readonly property string way: pdf.ways[ways.chosen]

            spacing: 14

            Choice {
                id: ways

                Layout.fillWidth: true
                names: pdf.ways.map(w => ({ join: root.tr("Join"), split: root.tr("Split"), smaller: root.tr("Make smaller") })[w])
            }

            Card {
                visible: pdf.way === "join"
                Layout.fillWidth: true
                Layout.fillHeight: true

                Rows {
                    id: order

                    anchors.fill: parent
                    anchors.margins: 8
                    model: root.files

                    delegate: Item {
                        id: sheet

                        required property string modelData
                        required property int index

                        function shift(by: int): void {
                            const files = [...root.files];
                            files.splice(sheet.index + by, 0, ...files.splice(sheet.index, 1));
                            root.files = files;
                        }

                        width: ListView.view.width
                        height: 44

                        Word {
                            x: 12
                            width: parent.width - 220
                            anchors.verticalCenter: parent.verticalCenter
                            text: `${sheet.index + 1}   ${sheet.modelData.split("/").pop()}`
                            elide: Text.ElideMiddle
                        }

                        Row {
                            anchors.right: parent.right
                            anchors.rightMargin: 8
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 6

                            Word {
                                anchors.verticalCenter: parent.verticalCenter
                                soft: true
                                rightPadding: 8
                                text: root.pagesText(root.facts.find(f => f.path === sheet.modelData)?.pages ?? 0)
                            }

                            Push {
                                implicitWidth: 34
                                implicitHeight: 30
                                usable: sheet.index > 0
                                text: "↑"
                                onClicked: sheet.shift(-1)
                            }

                            Push {
                                implicitWidth: 34
                                implicitHeight: 30
                                usable: sheet.index < root.files.length - 1
                                text: "↓"
                                onClicked: sheet.shift(1)
                            }
                        }
                    }
                }
            }

            Group {
                visible: pdf.way === "split"
                name: root.several ? root.tr("Pages") : root.pagesText(root.facts[0]?.pages ?? 0)

                Choice {
                    id: cut

                    Layout.fillWidth: true
                    names: [root.tr("Every page by itself"), root.tr("These pages")]
                }

                Entry {
                    id: ranges

                    visible: cut.chosen === 1
                    Layout.fillWidth: true
                    hint: root.tr("1-3, 5, 8-10: a file for each")
                }
            }

            Group {
                visible: pdf.way === "smaller"
                name: root.tr("Pictures in it")

                Choice {
                    id: pages

                    Layout.fillWidth: true
                    chosen: 1
                    names: [root.tr("Small"), root.tr("Good"), root.tr("Best")]
                }

                Word {
                    soft: true
                    text: root.tr("Text stays sharp and can still be searched")
                }
            }

            Item {
                visible: pdf.way !== "join"
                Layout.fillHeight: true
            }

            Foot {
                note: root.tr("The original files stay as they are")
                go: ({ join: root.tr("Join"), split: root.tr("Split"), smaller: root.tr("Make smaller") })[pdf.way]
                ready: pdf.way !== "split" || cut.chosen === 0 || ranges.text.trim() !== ""
                onDone: root.work("pdf", { way: pdf.way, ranges: cut.chosen === 1 ? ranges.text : "", quality: [40, 60, 80][pages.chosen] })
            }
        }
    }

    // --- Films and sound ---

    Component {
        id: mediaTool

        ColumnLayout {
            id: media

            readonly property bool film: root.facts.length === 0 || root.facts.some(f => f.film)
            readonly property var formats: media.film ? ["", "mp4", "webm", "mkv", "mp3", "m4a", "opus", "flac"] : ["", "mp3", "m4a", "opus", "flac", "wav"]
            readonly property string format: media.formats[format.chosen] ?? ""
            readonly property bool picture: ["mp4", "webm", "mkv"].includes(media.format)

            // 1:02:03, 2:03 or 45.5; -1 when it is none of them
            function seconds(text: string): real {
                if (text.trim() === "")
                    return 0;
                return /^\d+(:\d{1,2}){0,2}(\.\d+)?$/.test(text.trim()) ? text.trim().split(":").reduce((sum, part) => sum * 60 + Number(part), 0) : -1;
            }

            readonly property real start: media.seconds(from.text)
            readonly property real stop: media.seconds(to.text)
            readonly property bool cuts: media.start > 0 || media.stop > 0
            readonly property bool timesOk: media.start >= 0 && media.stop >= 0 && (media.stop === 0 || media.stop > media.start)

            spacing: 16

            Group {
                name: root.tr("Format")

                Choice {
                    id: format

                    Layout.fillWidth: true
                    names: media.formats.map(f => f === "" ? root.tr("Same") : ({ webm: "WebM", opus: "Opus" })[f] ?? f.toUpperCase())
                }
            }

            Group {
                visible: media.picture
                name: root.tr("Size of the file")

                Choice {
                    id: small

                    Layout.fillWidth: true
                    names: [root.tr("Like the original"), root.tr("Smaller"), root.tr("Smallest")]
                }
            }

            Group {
                visible: media.picture
                name: root.tr("Height of the picture")

                Choice {
                    id: height

                    Layout.fillWidth: true
                    names: [root.tr("As it is"), "1080", "720", "480"]
                }
            }

            Group {
                name: root.tr("Only a part")

                RowLayout {
                    spacing: 10

                    Entry {
                        id: from

                        implicitWidth: 130
                        hint: root.tr("From 0:00")
                    }

                    Entry {
                        id: to

                        implicitWidth: 130
                        hint: root.facts[0]?.seconds ? root.tr("To %1").arg(new Date(root.facts[0].seconds * 1000).toISOString().slice(11, 19)) : root.tr("To the end")
                    }

                    Tick {
                        id: exact

                        visible: media.format === "" && media.cuts && media.film
                        text: root.tr("Exact to the picture, slower")
                    }
                }
            }

            Item {
                Layout.fillHeight: true
            }

            Foot {
                note: !media.timesOk ? root.tr("Times are written like 1:30") : media.format === "" && !media.cuts ? root.tr("Choose a format or a part") : root.tr("The original files stay as they are")
                go: media.format === "" && media.cuts ? root.tr("Cut") : root.tr("Convert")
                ready: media.timesOk && (media.format !== "" || media.cuts)
                onDone: root.work("media", {
                    format: media.format, small: small.chosen, height: [0, 1080, 720, 480][height.chosen], start: media.start, stop: media.stop, exact: exact.on
                })
            }
        }
    }

    // --- Look into an archive ---

    Component {
        id: archiveTool

        ColumnLayout {
            id: archive

            property var items: []
            property bool locked: false
            property bool asks: false
            property bool loaded: false
            property string folder: ""
            property string password: ""
            // What lies in the folder that is open; archives often leave out the folders themselves
            readonly property var shown: {
                const seen = {};
                for (const item of archive.items) {
                    if (!item.path.startsWith(archive.folder))
                        continue;
                    const rest = item.path.slice(archive.folder.length).replace(/\/$/, "");
                    const name = rest.split("/")[0];
                    if (name === "")
                        continue;
                    const inside = rest.length > name.length;
                    const entry = seen[name] ?? { name, path: archive.folder + name, dir: false, size: 0, time: 0 };
                    seen[name] = entry;
                    entry.dir = entry.dir || inside || item.dir;
                    entry.size += item.size;
                    entry.time = Math.max(entry.time, item.time);
                }
                return Object.values(seen).sort((a, b) => b.dir - a.dir || a.name.localeCompare(b.name));
            }

            function read(): void {
                root.ask("look", { password: archive.password }, a => {
                    archive.asks = Boolean(a.locked) && !a.ok;
                    archive.locked = Boolean(a.locked);
                    archive.items = a.items ?? [];
                    archive.loaded = a.ok;
                });
            }

            spacing: 12
            Component.onCompleted: read()

            RowLayout {
                visible: !archive.asks
                spacing: 10

                Push {
                    implicitWidth: 40
                    usable: archive.folder !== ""
                    text: "↑"
                    onClicked: archive.folder = archive.folder.replace(/[^/]+\/$/, "")
                }

                Word {
                    Layout.fillWidth: true
                    text: [root.first, ...archive.folder.split("/").filter(p => p)].join("  ›  ")
                    elide: Text.ElideMiddle
                }
            }

            Card {
                Layout.fillWidth: true
                Layout.fillHeight: true

                Word {
                    visible: !archive.asks && archive.shown.length === 0
                    anchors.centerIn: parent
                    soft: true
                    text: archive.loaded ? root.tr("It is empty") : root.error ? "" : root.tr("Reading…")
                }

                Rows {
                    id: list

                    visible: !archive.asks
                    anchors.fill: parent
                    anchors.margins: 8
                    model: archive.shown

                    delegate: Rectangle {
                        id: thing

                        required property var modelData
                        required property int index

                        function enter(): void {
                            if (thing.modelData.dir)
                                archive.folder = `${thing.modelData.path}/`;
                            else if (!archive.locked || archive.password !== "")
                                root.ask("one", { item: thing.modelData.path, password: archive.password }, null);
                            else
                                root.error = root.tr("Type the password below first");
                        }

                        width: ListView.view.width
                        height: look.borders ? 32 : 40
                        radius: look.borders ? 4 : 12
                        color: thingMouse.containsMouse ? look.cardHover : "transparent"

                        Image {
                            x: 10
                            anchors.verticalCenter: parent.verticalCenter
                            width: 20
                            height: 20
                            sourceSize: Qt.size(40, 40)
                            source: Quickshell.iconPath(thing.modelData.dir ? "folder" : /\.(png|jpe?g|webp|avif|heic|gif|svg)$/i.test(thing.modelData.name) ? "image-x-generic" : "text-x-generic", true)
                        }

                        Word {
                            x: 42
                            width: parent.width - 300
                            anchors.verticalCenter: parent.verticalCenter
                            text: thing.modelData.name
                            elide: Text.ElideMiddle
                        }

                        Word {
                            anchors.right: parent.right
                            anchors.rightMargin: 120
                            anchors.verticalCenter: parent.verticalCenter
                            soft: true
                            text: thing.modelData.time > 0 ? new Date(thing.modelData.time).toLocaleDateString(Qt.locale(), Locale.ShortFormat) : ""
                        }

                        Word {
                            anchors.right: parent.right
                            anchors.rightMargin: 14
                            anchors.verticalCenter: parent.verticalCenter
                            soft: true
                            text: root.sizeText(thing.modelData.size)
                        }

                        MouseArea {
                            id: thingMouse

                            anchors.fill: parent
                            hoverEnabled: true
                            onDoubleClicked: thing.enter()
                        }
                    }
                }

                ColumnLayout {
                    visible: archive.asks
                    anchors.centerIn: parent
                    width: 320
                    spacing: 12

                    Word {
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                        text: root.tr("This archive has a password")
                    }

                    Entry {
                        id: key

                        Layout.fillWidth: true
                        secret: true
                        hint: root.tr("Password")
                        onAccepted: {
                            archive.password = key.text;
                            archive.read();
                        }
                    }

                    Push {
                        Layout.alignment: Qt.AlignHCenter
                        main: true
                        text: root.tr("Open")
                        onClicked: key.accepted()
                    }
                }
            }

            Entry {
                visible: archive.locked && !archive.asks
                Layout.fillWidth: true
                secret: true
                hint: root.tr("Password of the files")
                text: archive.password
                onTextChanged: archive.password = text
            }

            Foot {
                visible: !archive.asks
                note: archive.loaded ? root.tr("%1 entries, %2 unpacked").arg(archive.items.length).arg(root.sizeText(archive.items.reduce((sum, i) => sum + i.size, 0))) : ""
                go: root.tr("Unpack here")
                ready: archive.loaded && (!archive.locked || archive.password !== "")
                onDone: root.work("unpack", { password: archive.password })
            }
        }
    }

    // --- Pack ---

    Component {
        id: packTool

        ColumnLayout {
            id: pack

            readonly property string kind: ["zip", "7z", "tar.zst"][kind.chosen]
            readonly property bool sure: key.text === "" || key.text === again.text

            spacing: 16

            Group {
                name: root.tr("Name")

                Entry {
                    id: name

                    Layout.fillWidth: true
                    text: root.several ? String(root.files[0]).split("/").slice(-2)[0] : root.first.replace(/(.)\.[^.]+$/, "$1")
                }
            }

            Group {
                name: root.tr("Format")

                Choice {
                    id: kind

                    Layout.fillWidth: true
                    names: [root.tr("ZIP, opens everywhere"), root.tr("7z, smallest"), root.tr("tar.zst, fastest")]
                }
            }

            Group {
                visible: pack.kind !== "tar.zst"
                name: root.tr("Password, if you want one")

                RowLayout {
                    spacing: 10

                    Entry {
                        id: key

                        Layout.fillWidth: true
                        secret: true
                        hint: root.tr("Password")
                    }

                    Entry {
                        id: again

                        Layout.fillWidth: true
                        enabled: key.text !== ""
                        secret: true
                        hint: root.tr("Once more")
                    }
                }
            }

            Item {
                Layout.fillHeight: true
            }

            Foot {
                note: !pack.sure && again.text !== "" ? root.tr("The passwords are not the same") : key.text !== "" && pack.kind === "zip" ? root.tr("The names in a ZIP can still be seen") : ""
                go: root.tr("Pack")
                ready: name.text.trim() !== "" && (pack.kind === "tar.zst" || pack.sure)
                onDone: root.work("pack", { name: name.text.trim(), format: pack.kind, password: pack.kind === "tar.zst" ? "" : key.text })
            }
        }
    }

    // --- Who uses it ---

    Component {
        id: usingTool

        ColumnLayout {
            id: using

            property var found: []
            property int unseen: 0
            property bool loaded: false

            function read(): void {
                root.ask("using", {}, a => {
                    using.found = a.found ?? [];
                    using.unseen = a.unseen ?? 0;
                    using.loaded = true;
                });
            }

            spacing: 12
            Component.onCompleted: read()

            Card {
                Layout.fillWidth: true
                Layout.fillHeight: true

                Word {
                    visible: using.found.length === 0
                    anchors.centerIn: parent
                    soft: true
                    text: using.loaded ? root.tr("No program of yours is using it") : root.tr("Looking…")
                }

                Rows {
                    anchors.fill: parent
                    anchors.margins: 8
                    model: using.found

                    delegate: Item {
                        id: program

                        required property var modelData
                        property bool asked: false

                        width: ListView.view.width
                        height: 58

                        Image {
                            x: 12
                            anchors.verticalCenter: parent.verticalCenter
                            width: 28
                            height: 28
                            sourceSize: Qt.size(56, 56)
                            source: Quickshell.iconPath(DesktopEntries.heuristicLookup(program.modelData.app || program.modelData.name)?.icon || "application-x-executable", "application-x-executable")
                        }

                        Column {
                            x: 54
                            width: parent.width - 190
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 2

                            Word {
                                width: parent.width
                                text: program.modelData.title || program.modelData.name
                            }

                            Word {
                                width: parent.width
                                soft: true
                                elide: Text.ElideMiddle
                                text: `${program.modelData.name} · ${program.modelData.files.length > 1 ? root.tr("%1 files").arg(program.modelData.files.length) : program.modelData.files[0].split("/").pop()}`
                            }
                        }

                        Push {
                            anchors.right: parent.right
                            anchors.rightMargin: 10
                            anchors.verticalCenter: parent.verticalCenter
                            main: program.asked
                            text: program.asked ? root.tr("Really close?") : root.tr("Close it")
                            onClicked: {
                                if (!program.asked) {
                                    program.asked = true;
                                    return;
                                }
                                root.ask("close", { pid: program.modelData.pid, started: program.modelData.started }, () => again.restart());
                            }
                        }
                    }
                }

                Timer {
                    id: again

                    interval: 700
                    onTriggered: using.read()
                }
            }

            Foot {
                note: using.unseen > 0 ? root.tr("%1 programs of the system cannot be looked into").arg(using.unseen) : ""

                Push {
                    text: root.tr("Look again")
                    onClicked: using.read()
                }
            }
        }
    }
}
