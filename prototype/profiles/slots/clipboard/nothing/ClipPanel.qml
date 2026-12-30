// SPDX-License-Identifier: GPL-3.0-or-later
// From: upstream/glyph-rice/config/quickshell/glyph/clip/Clip.qml
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import "../../../styles/nothing"
import "../../../styles/nothing/glyph"

// qmllint disable uncreatable-type
PanelWindow {
    // qmllint enable uncreatable-type
    id: root

    required property var tokens
    required property var services
    required property var bus
    property bool committed: false
    property bool open: false

    property int filter: 0
    property int sel: 0
    property string ask: ""
    property int choice: 0

    readonly property bool surfaceReady: true
    readonly property bool mustMap: false
    readonly property string surfaceNamespace: WlrLayershell.namespace
    readonly property int reportedExclusiveZone: 0
    readonly property string screenNameKey: root.screen?.name ?? ""
    readonly property real t: motion.progress
    readonly property var past: root.services.clipboard
    readonly property bool keeps: root.past.available && root.past.enabled
    readonly property string query: search.text.toLowerCase()
    readonly property var filters: ["all", "text", "links", "images"]
    readonly property var signs: ({
        code: "\u{F0169}", text: "\u{F09A8}", link: "\u{F0337}", image: "\u{F02E9}", color: "\u{F03D8}", file: "\u{F0214}"
    })
    readonly property var words: ({
        code: root.tr("code"), text: root.tr("text"), link: root.tr("link"), image: root.tr("image"), color: root.tr("color"), file: root.tr("file")
    })

    readonly property var entries: Array.from(root.keeps && root.visible ? root.past.items : []).map(e => Object.assign({
        type: e.kind === "image" ? "image" : root.kind(e.text),
        lower: e.text.toLowerCase(),
        preview: e.kind === "image" ? e.size || root.tr("Picture") : e.text.replace(/\s+/g, " ").trim(),
        about: [e.format, e.bytes >= 1024 ? root.weight(e.bytes) : ""].filter(Boolean).join(" · ")
    }, e))
    readonly property var view: root.entries.filter(e => (root.filter === 0 || root.filter === 2 && e.type === "link" || root.filter === 3 && e.type === "image"
        || root.filter === 1 && e.type !== "link" && e.type !== "image") && (!root.query || e.lower.includes(root.query)))
    readonly property var cur: root.view[root.sel] ?? null

    readonly property var choices: root.ask === "clear" ? [
        { text: root.tr("cancel"), run: () => root.ask = "" },
        { text: root.tr("clear all"), run: () => { root.ask = ""; root.past.clear(); } }
    ] : [
        { text: root.past.paused ? root.tr("resume") : root.tr("pause"), run: () => { root.ask = ""; root.past.paused = !root.past.paused; } },
        ...(root.entries.some(e => !e.pinned) ? [{ text: root.tr("clear all"), run: () => { root.choice = 0; root.ask = "clear"; } }] : [])
    ]

    function tr(text: string): string {
        return root.services.i18n?.tr(text) ?? text;
    }

    function kind(text: string): string {
        const t = text.trim();
        if (/^#([0-9a-f]{3}|[0-9a-f]{6}|[0-9a-f]{8})$/i.test(t))
            return "color";
        if (/^https?:\/\/\S+$/.test(t))
            return "link";
        if (/^(file:\/\/|~?\/)\S+$/.test(t))
            return "file";
        return /[{};]|^(sudo|git|cd|qs|hyprctl|pacman|paru|yay|npm|cargo|systemctl|sh|bash|curl) /.test(t) ? "code" : "text";
    }

    function weight(bytes: real): string {
        return bytes < 1048576 ? `${Math.ceil(bytes / 1024)} KiB` : `${(bytes / 1048576).toFixed(1)} MiB`;
    }

    function fromWeb(text: string): string {
        const s = text.trim();
        return s.length === 9 ? "#" + s.slice(7) + s.slice(1, 7) : s;
    }

    function close(): void {
        root.bus.close("clipboard", root.screenNameKey);
    }

    function move(by: int): void {
        if (root.view.length)
            root.sel = Math.max(0, Math.min(root.sel + by, root.view.length - 1));
    }

    function fire(): void {
        if (!root.open || !root.cur)
            return;
        const key = root.cur.key;
        root.close();
        root.past.paste(key);
    }

    function hold(): void {
        if (root.cur)
            root.past.setPinned(root.cur.key, !root.cur.pinned);
    }

    function burn(): void {
        if (root.cur && !root.cur.pinned)
            root.past.remove(root.cur.key);
    }

    function start(): void {
        const place = root.past.takePlace();
        search.text = "";
        root.filter = 0;
        root.sel = 0;
        root.choice = 0;
        root.ask = place?.menu ? "menu" : "";
        root.past.refresh();
        search.input.forceActiveFocus();
    }

    function show(): void {
        Motion.services = root.services;
        if (root.open && root.committed)
            motion.open();
        else
            motion.close();
    }

    onOpenChanged: {
        if (root.open)
            root.start();
        root.show();
    }
    onCommittedChanged: root.show()
    Component.onCompleted: {
        if (root.open)
            root.start();
        root.show();
    }
    onVisibleChanged: {
        if (root.visible)
            search.input.forceActiveFocus();
    }
    onQueryChanged: root.sel = 0
    onFilterChanged: root.sel = 0
    onViewChanged: root.sel = Math.max(0, Math.min(root.sel, root.view.length - 1))
    onSelChanged: rows.positionViewAtIndex(root.sel, ListView.Contain)

    visible: root.committed && (root.open || motion.running)
    color: "transparent"
    anchors { top: true; bottom: true; left: true; right: true }
    WlrLayershell.namespace: "muda-proto-clipboard-nothing"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.exclusionMode: ExclusionMode.Ignore
    WlrLayershell.keyboardFocus: root.open && root.visible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    Skin {
        tokens: root.tokens
        services: root.services
    }

    PanelMotion {
        id: motion

        enterTime: Math.round(350 * Motion.factor)
        exitTime: Math.round(350 * Motion.factor)
    }

    Connections {
        target: root.services.session ?? null

        function onLockedChanged(): void {
            if (root.services.session.locked && root.open)
                root.close();
        }
    }

    Rectangle {
        anchors.fill: parent
        color: Theme.scrim
        opacity: motion.fade

        MouseArea {
            anchors.fill: parent
            onClicked: root.close()
        }
    }

    FocusScope {
        id: stage

        readonly property real s: Math.max(1, Theme.scaleOf(root.screen))
        readonly property real edge: Math.min(140, stage.height * 0.13)

        width: parent.width / stage.s
        height: parent.height / stage.s
        scale: stage.s
        transformOrigin: Item.TopLeft
        focus: true
        enabled: root.open

        Rectangle {
            id: panel

            x: (stage.width - width) / 2
            y: stage.edge + 24 * (1 - root.t)
            width: Math.min(1120, stage.width - 32)
            height: Math.min(stage.height - 2 * stage.edge, 760)
            opacity: motion.fade
            radius: Theme.corner(44)
            color: Theme.surf("panels")
            border { width: 1; color: Theme.rim("panels") }

            MouseArea {
                anchors.fill: parent
            }

            SearchPill {
                id: search

                x: 34
                y: 30
                width: parent.width - 68
                hint: root.tr("Search clipboard")
                chips: root.filters.map(f => root.tr(f))
                at: root.filter
                onPicked: i => {
                    root.filter = i;
                    search.input.forceActiveFocus();
                }

                input.Keys.onPressed: event => {
                    const ctrl = event.modifiers & Qt.ControlModifier;
                    const key = event.key;
                    const enter = key === Qt.Key_Return || key === Qt.Key_Enter;
                    const n = root.choices.length;
                    if (root.ask && key === Qt.Key_Escape)
                        root.ask = "";
                    else if (root.ask && enter)
                        root.choices[root.choice].run();
                    else if (root.ask && [Qt.Key_Right, Qt.Key_Tab].includes(key))
                        root.choice = (root.choice + 1) % n;
                    else if (root.ask && [Qt.Key_Left, Qt.Key_Backtab].includes(key))
                        root.choice = (root.choice + n - 1) % n;
                    else if (key === Qt.Key_Escape)
                        root.close();
                    else if (enter && !root.keeps && root.past.available)
                        root.past.setEnabled(true);
                    else if (enter)
                        root.fire();
                    else if (key === Qt.Key_Tab)
                        root.filter = (root.filter + 1) % 4;
                    else if (key === Qt.Key_Backtab)
                        root.filter = (root.filter + 3) % 4;
                    else if (key === Qt.Key_Down || ctrl && key === Qt.Key_J)
                        root.move(1);
                    else if (key === Qt.Key_Up || ctrl && key === Qt.Key_K)
                        root.move(-1);
                    else if (key === Qt.Key_PageDown || key === Qt.Key_PageUp)
                        root.move(key === Qt.Key_PageDown ? 6 : -6);
                    else if (ctrl && key === Qt.Key_P)
                        root.hold();
                    else if (root.keeps && (key === Qt.Key_Menu || ctrl && key === Qt.Key_M)) {
                        root.choice = 0;
                        root.ask = "menu";
                    } else if (key === Qt.Key_Delete && !ctrl)
                        root.burn();
                    else
                        return;
                    event.accepted = true;
                }
            }

            Item {
                id: head

                x: 42
                y: search.y + search.height + 30
                width: rows.width - 8
                height: 34

                Row {
                    anchors { left: parent.left; verticalCenter: parent.verticalCenter }
                    visible: root.ask !== "clear"
                    spacing: 14

                    Num {
                        anchors.baseline: unit.baseline
                        text: root.view.length
                        font.pixelSize: 34
                    }

                    Lb {
                        id: unit

                        text: root.past.paused ? root.tr("paused") : root.view.length === 1 ? root.tr("entry") : root.tr("entries")
                    }
                }

                Lb {
                    anchors { left: parent.left; right: tools.left; rightMargin: 12; verticalCenter: parent.verticalCenter }
                    visible: root.ask === "clear"
                    wrapMode: Text.WordWrap
                    maximumLineCount: 2
                    elide: Text.ElideRight
                    text: root.tr("Clear everything that is not pinned?")
                    px: 11
                    color: Theme.fg
                }

                Row {
                    id: tools

                    anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                    visible: root.keeps

                    Repeater {
                        model: root.choices

                        Chip {
                            required property var modelData
                            required property int index

                            text: modelData.text
                            on: root.ask !== "" && root.choice === index
                            onTapped: modelData.run()
                        }
                    }
                }
            }

            ListView {
                id: rows

                anchors { left: parent.left; leftMargin: 34; top: head.bottom; topMargin: 18; bottom: parent.bottom; bottomMargin: 34 }
                width: Math.min(500, (panel.width - 92) * 0.48)
                clip: true
                spacing: 4
                boundsBehavior: Flickable.StopAtBounds
                model: ScriptModel {
                    objectProp: "key"
                    values: root.view
                }
                delegate: Entry {}
            }

            Rectangle {
                id: card

                anchors { left: rows.right; leftMargin: 24; right: parent.right; rightMargin: 34; top: head.top; bottom: parent.bottom; bottomMargin: 34 }
                radius: Theme.corner(40)
                color: Theme.tile("panels")

                Lb {
                    id: kindLb

                    anchors { left: parent.left; leftMargin: 30; right: acts.left; rightMargin: 8 }
                    y: 30
                    elide: Text.ElideRight
                    text: root.cur ? `${root.words[root.cur.type]} · ${root.sel + 1} / ${root.view.length}` : ""
                }

                Row {
                    id: acts

                    anchors { right: parent.right; rightMargin: 18; verticalCenter: kindLb.verticalCenter }
                    visible: root.cur !== null

                    Chip {
                        text: root.cur?.pinned ? root.tr("pinned") : root.tr("pin")
                        on: root.cur?.pinned ?? false
                        onTapped: root.hold()
                    }

                    Chip {
                        visible: !(root.cur?.pinned ?? true)
                        text: root.tr("delete")
                        onTapped: root.burn()
                    }
                }

                Loader {
                    anchors { left: parent.left; right: parent.right; top: kindLb.bottom; bottom: parent.bottom; margins: 30; topMargin: 26 }
                    clip: true
                    active: root.visible
                    sourceComponent: root.cur ? ({ text: textPart, code: codePart, link: linkPart, color: colorPart, image: imagePart, file: filePart })[root.cur.type] : emptyPart
                }
            }

            Row {
                anchors { horizontalCenter: parent.horizontalCenter; top: parent.bottom; topMargin: 28 }
                spacing: 34

                Repeater {
                    model: [`↑↓ ${root.tr("select")}`, `↵ ${root.tr("paste")}`, `tab ${root.tr("filter")}`, `^p ${root.tr("pin")}`, `del ${root.tr("delete")}`, `^m ${root.tr("more")}`, `esc ${root.tr("close")}`]

                    Lb {
                        required property string modelData

                        text: modelData
                    }
                }
            }
        }
    }

    component Entry: Rectangle {
        id: row

        required property var modelData
        required property int index
        readonly property string type: row.modelData.type
        readonly property bool on: root.sel === row.index

        width: rows.width
        height: 64
        radius: Theme.corner(32)
        color: row.on ? Theme.fg : "transparent"

        Tap {
            activeFocusOnTab: false
            radius: row.radius
            onTapped: {
                if (row.on)
                    root.fire();
                else
                    root.sel = row.index;
            }
            onMenu: {
                root.sel = row.index;
                root.hold();
            }
        }

        Rectangle {
            id: dot

            x: 8
            anchors.verticalCenter: parent.verticalCenter
            width: 48
            height: 48
            radius: 24
            color: row.type === "color" ? root.fromWeb(row.modelData.text) : row.on ? (Theme.light ? Theme.s1 : Theme.ink) : Theme.tile("panels")
            border { width: row.type === "color" ? 1 : 0; color: Theme.s3 }

            Icon {
                anchors.centerIn: parent
                visible: row.type !== "image" && row.type !== "color"
                text: root.signs[row.type]
                font.pixelSize: 22
            }

            Loader {
                anchors.fill: parent
                active: root.visible && row.type === "image"
                sourceComponent: Art {
                    step: 3
                    cache: false
                    thumbSize: Qt.size(48, 48)
                    url: Theme.url(row.modelData.picture)
                }
            }
        }

        Column {
            anchors { left: dot.right; leftMargin: 14; right: tail.left; rightMargin: 14; verticalCenter: parent.verticalCenter }
            spacing: 3

            Text {
                width: parent.width
                elide: Text.ElideRight
                textFormat: Text.PlainText
                text: row.modelData.preview
                font { family: Theme.ui; pixelSize: 15; weight: Font.Medium }
                color: row.on ? Theme.ink : Theme.fg
            }

            Lb {
                width: parent.width
                elide: Text.ElideRight
                text: [root.words[row.type], row.modelData.about].filter(Boolean).join(" · ")
                px: 10
                color: row.on ? Theme.ink : Theme.grey
                opacity: row.on ? 0.7 : 1
            }
        }

        Row {
            id: tail

            anchors { right: parent.right; rightMargin: 20; verticalCenter: parent.verticalCenter }
            spacing: 12

            Icon {
                anchors.verticalCenter: parent.verticalCenter
                visible: row.modelData.pinned
                text: "\u{F0403}"
                font.pixelSize: 16
                color: row.on ? Theme.ink : Theme.fg
            }

            Num {
                anchors.verticalCenter: parent.verticalCenter
                text: String(row.index + 1).padStart(2, "0")
                font.pixelSize: 26
                color: row.on ? Theme.ink : Theme.mute
            }
        }
    }

    Component {
        id: textPart

        Text {
            text: root.cur?.text ?? ""
            textFormat: Text.PlainText
            wrapMode: Text.Wrap
            elide: Text.ElideRight
            font { family: Theme.ui; pixelSize: 26; weight: Font.Light }
            lineHeight: 1.2
            color: Theme.fg
        }
    }

    Component {
        id: codePart

        Text {
            text: root.cur?.text ?? ""
            textFormat: Text.PlainText
            wrapMode: Text.Wrap
            elide: Text.ElideRight
            font { family: Theme.mono; pixelSize: 14 }
            lineHeight: 1.6
            color: Theme.fg
        }
    }

    Component {
        id: linkPart

        Column {
            spacing: 14

            Text {
                width: parent.width
                elide: Text.ElideRight
                textFormat: Text.PlainText
                text: root.cur?.text.match(/^\w+:\/\/([^\/?#]+)/)?.[1] ?? root.cur?.text ?? ""
                font { family: Theme.ui; pixelSize: 44; weight: Font.Medium; letterSpacing: -0.88 }
                color: Theme.fg
            }

            Mono {}
        }
    }

    Component {
        id: colorPart

        Column {
            id: colour

            readonly property color c: root.cur?.type === "color" ? root.fromWeb(root.cur.text) : "transparent"

            spacing: 28

            Rectangle {
                width: 200
                height: 200
                radius: 100
                color: colour.c
                border { width: 1; color: Theme.s3 }
            }

            Num {
                text: root.cur?.text.trim().toUpperCase() ?? ""
                font.pixelSize: 64
            }

            Lb {
                text: `rgb ${[colour.c.r, colour.c.g, colour.c.b].map(v => Math.round(v * 255)).join(" ")}`
            }
        }
    }

    Component {
        id: imagePart

        Column {
            spacing: 22

            Image {
                width: parent.width
                height: Math.max(1, parent.height - dims.height - parent.spacing)
                source: width > 0 && root.cur?.picture ? Theme.url(root.cur.picture) : ""
                sourceSize: Qt.size(Math.max(1, width), Math.max(1, height))
                cache: false
                fillMode: Image.PreserveAspectFit
                horizontalAlignment: Image.AlignLeft
                asynchronous: true
                layer.enabled: true
                layer.effect: Dm { step: 3 }
            }

            Row {
                id: dims

                spacing: 14

                Num {
                    anchors.baseline: about.baseline
                    visible: text !== ""
                    text: root.cur?.size ?? ""
                    font.pixelSize: 34
                }

                Lb {
                    id: about

                    text: root.cur?.about ?? ""
                }
            }
        }
    }

    Component {
        id: filePart

        Column {
            spacing: 20

            Rectangle {
                width: 96
                height: 96
                radius: 48
                color: Theme.s3

                Icon {
                    anchors.centerIn: parent
                    text: root.signs.file
                    font.pixelSize: 40
                }
            }

            Text {
                width: parent.width
                elide: Text.ElideRight
                textFormat: Text.PlainText
                text: root.cur?.text.trim().replace(/\/$/, "").split("/").pop() ?? ""
                font { family: Theme.ui; pixelSize: 34; weight: Font.Medium; letterSpacing: -0.68 }
                color: Theme.fg
            }

            Mono {}
        }
    }

    Component {
        id: emptyPart

        Item {
            Column {
                anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter }
                spacing: 18

                Icon {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "\u{F014C}"
                    font.pixelSize: 48
                    color: Theme.mute
                }

                Lb {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    text: !root.past.available ? root.tr("The programs cliphist and wl-clipboard are missing")
                        : !root.past.enabled ? root.tr("Clipboard history is off")
                        : root.past.error ? root.past.error
                        : root.entries.length ? root.tr("no matches")
                        : root.past.busy ? root.tr("reading")
                        : root.tr("clipboard is empty")
                }

                Chip {
                    anchors.horizontalCenter: parent.horizontalCenter
                    visible: root.past.available && !root.past.enabled
                    text: root.tr("turn on")
                    on: true
                    onTapped: root.past.setEnabled(true)
                }
            }
        }
    }

    component Mono: Text {
        width: parent?.width ?? 0
        textFormat: Text.PlainText
        wrapMode: Text.WrapAnywhere
        maximumLineCount: 8
        elide: Text.ElideRight
        text: root.cur?.text.trim() ?? ""
        font { family: Theme.mono; pixelSize: 14 }
        lineHeight: 1.5
        color: Theme.grey
    }
}
