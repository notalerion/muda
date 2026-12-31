// SPDX-License-Identifier: GPL-3.0-or-later
// From: upstream/glyph-rice/config/quickshell/glyph/clip/Clip.qml
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import qs.pieces
import "../../../styles/nothing"
import "../../../styles/nothing/glyph"

PanelView {
    id: root

    required property ShellScreen screen
    required property var services
    property bool open: false

    property int filter: 0
    property string ask: ""
    property int choice: 0

    readonly property real t: way.progress
    readonly property var past: root.services.clipboard
    readonly property var filters: ["all", "text", "links", "images"]
    readonly property var signs: ({
        code: "\u{F0169}", text: "\u{F09A8}", link: "\u{F0337}", image: "\u{F02E9}", color: "\u{F03D8}", file: "\u{F0214}"
    })
    readonly property var words: ({
        code: root.tr("code"), text: root.tr("text"), link: root.tr("link"), image: root.tr("image"), color: root.tr("color"), file: root.tr("file")
    })

    readonly property var entries: (history.usable && root.visible ? root.past.items : []).map(e => Object.assign({
        type: e.kind === "image" ? "image" : root.kind(e.text),
        preview: e.kind === "image" ? e.size || root.tr("Picture") : e.text.replace(/\s+/g, " ").trim(),
        about: [e.format, e.bytes >= 1024 ? Size.words(e.bytes) : ""].filter(Boolean).join(" · ")
    }, e))
    readonly property var choices: root.ask === "clear" ? [
        { text: root.tr("cancel"), run: () => root.ask = "" },
        { text: root.tr("clear all"), run: () => { root.ask = ""; root.past.clear(); } }
    ] : [
        { text: root.past.paused ? root.tr("resume") : root.tr("pause"), run: () => { root.ask = ""; root.past.paused = !root.past.paused; } },
        ...(history.clearable ? [{ text: root.tr("clear all"), run: () => { root.choice = 0; root.ask = "clear"; } }] : [])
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

    function fromWeb(text: string): string {
        const s = text.trim();
        return s.length === 9 ? "#" + s.slice(7) + s.slice(1, 7) : s;
    }

    function close(): void {
        root.closeRequested();
    }

    motion: way
    firstFocus: search.input
    onOpening: {
        const place = root.past.takePlace();
        search.text = "";
        root.filter = 0;
        root.choice = 0;
        root.ask = place?.menu ? "menu" : "";
        history.start();
    }
    onFilterChanged: history.at = 0

    ClipboardChoice {
        id: history

        past: root.past
        open: root.open
        list: rows
        entries: root.entries
        typed: search.text
        pinnedStay: true
        fits: e => root.filter === 0 || root.filter === (e.type === "link" ? 2 : e.type === "image" ? 3 : 1)
        onDone: root.close()
    }

    PanelMotion {
        id: way

        enterTime: Math.round(350 * Motion.factor)
    }

    Rectangle {
        anchors.fill: parent
        color: Theme.scrim
        opacity: way.fade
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

        Rectangle {
            id: panel

            x: (stage.width - width) / 2
            y: stage.edge + 24 * (1 - root.t)
            width: Math.min(1120, stage.width - 32)
            height: Math.min(stage.height - 2 * stage.edge, 760)
            opacity: way.fade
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
                    else if (key === Qt.Key_Tab)
                        root.filter = (root.filter + 1) % 4;
                    else if (key === Qt.Key_Backtab)
                        root.filter = (root.filter + 3) % 4;
                    else if (history.usable && (key === Qt.Key_Menu || ctrl && key === Qt.Key_M)) {
                        root.choice = 0;
                        root.ask = "menu";
                    } else {
                        history.press(event);
                        return;
                    }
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
                        text: history.view.length
                        font.pixelSize: 34
                    }

                    Lb {
                        id: unit

                        text: root.past.paused ? root.tr("paused") : history.view.length === 1 ? root.tr("entry") : root.tr("entries")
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
                    visible: history.usable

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
                model: history.model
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
                    text: history.current ? `${root.words[history.current.type]} · ${history.at + 1} / ${history.view.length}` : ""
                }

                Row {
                    id: acts

                    anchors { right: parent.right; rightMargin: 18; verticalCenter: kindLb.verticalCenter }
                    visible: history.current !== null

                    Chip {
                        text: history.current?.pinned ? root.tr("pinned") : root.tr("pin")
                        on: history.current?.pinned ?? false
                        onTapped: history.pin(history.current)
                    }

                    Chip {
                        visible: !(history.current?.pinned ?? true)
                        text: root.tr("delete")
                        onTapped: history.remove(history.current)
                    }
                }

                Loader {
                    anchors { left: parent.left; right: parent.right; top: kindLb.bottom; bottom: parent.bottom; margins: 30; topMargin: 26 }
                    clip: true
                    active: root.visible
                    sourceComponent: history.current ? ({ text: textPart, code: codePart, link: linkPart, color: colorPart, image: imagePart, file: filePart })[history.current.type] : emptyPart
                }
            }

            KeyHints {
                anchors { horizontalCenter: parent.horizontalCenter; top: parent.bottom; topMargin: 28 }
                plated: (root.screen?.height ?? 0) > (root.screen?.width ?? 0)
                words: [`↑↓ ${root.tr("select")}`, `↵ ${root.tr("paste")}`, `tab ${root.tr("filter")}`, `^p ${root.tr("pin")}`, `del ${root.tr("delete")}`, `^m ${root.tr("more")}`, `esc ${root.tr("close")}`]
            }
        }
    }

    component Entry: Rectangle {
        id: row

        required property var modelData
        required property int index
        readonly property string type: row.modelData.type
        readonly property bool on: history.at === row.index

        width: rows.width
        height: 64
        radius: Theme.corner(32)
        color: row.on ? Theme.fg : "transparent"

        Tap {
            activeFocusOnTab: false
            radius: row.radius
            onTapped: {
                if (row.on)
                    history.paste(row.modelData);
                else
                    history.at = row.index;
            }
            onMenu: {
                history.at = row.index;
                history.pin(row.modelData);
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
            text: history.current?.text ?? ""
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
            text: history.current?.text ?? ""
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
                text: history.current?.text.match(/^\w+:\/\/([^\/?#]+)/)?.[1] ?? history.current?.text ?? ""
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

            readonly property color c: history.current?.type === "color" ? root.fromWeb(history.current.text) : "transparent"

            spacing: 28

            Rectangle {
                width: 200
                height: 200
                radius: 100
                color: colour.c
                border { width: 1; color: Theme.s3 }
            }

            Num {
                text: history.current?.text.trim().toUpperCase() ?? ""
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
                source: width > 0 && history.current?.picture ? Theme.url(history.current.picture) : ""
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
                    text: history.current?.size ?? ""
                    font.pixelSize: 34
                }

                Lb {
                    id: about

                    text: history.current?.about ?? ""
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
                text: history.current?.text.trim().replace(/\/$/, "").split("/").pop() ?? ""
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
                    text: history.lacking === "programs" ? root.tr("The programs cliphist and wl-clipboard are missing")
                        : history.lacking === "off" ? root.tr("Clipboard history is off")
                        : history.lacking === "failed" ? root.past.error
                        : history.lacking === "unmatched" ? root.tr("no matches")
                        : history.lacking === "reading" ? root.tr("reading")
                        : root.tr("clipboard is empty")
                }

                Chip {
                    anchors.horizontalCenter: parent.horizontalCenter
                    visible: history.lacking === "off"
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
        text: history.current?.text.trim() ?? ""
        font { family: Theme.mono; pixelSize: 14 }
        lineHeight: 1.5
        color: Theme.grey
    }
}
