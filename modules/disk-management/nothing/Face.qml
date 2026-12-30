// SPDX-License-Identifier: GPL-3.0-or-later
// From: upstream/glyph-rice/config/quickshell/glyph/prefs/Idle.qml (GPL-3.0), the line of dots with its marks
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls.Basic
import Quickshell
import "parts" as Parts

FocusScope {
    id: root

    required property var model
    required property var look

    readonly property bool dark: look.dark
    readonly property color base: look.base
    readonly property color card: look.content
    readonly property color hover: look.hover
    readonly property color line: look.line
    readonly property color text: look.text
    readonly property color dim: look.dim
    readonly property color red: look.red
    readonly property color point: look.frame?.accent || look.red
    readonly property color quiet: look.quiet
    readonly property string font: look.font
    readonly property string monoFont: look.monoFont
    readonly property string dotFont: look.dotFont
    readonly property alias whole: form.whole
    readonly property string rootName: model.tr("System")

    property string chosen: ""
    readonly property int at: Math.max(0, model.disks.findIndex(d => d.device === chosen))
    readonly property var disk: model.disks[at] ?? null
    readonly property var parts: disk?.parts ?? []
    readonly property var shades: dark ? ["#f2f2f2", "#8c8c8c", "#c4c4c4", "#5f5f5f"] : ["#0b0b0b", "#8c8c8c", "#4a4a4a", "#adadad"]

    function shadeOf(p: var, index: int): color {
        return p.free ? root.line : root.shades[index % root.shades.length];
    }

    function wordOf(d: var, index: int): string {
        return d.kind === "cd" ? root.model.tr("CD-ROM %1").arg(index) : root.model.tr("Disk %1").arg(index);
    }

    function share(p: var): real {
        return p.avail < 0 || !p.size ? -1 : 1 - p.avail / p.size;
    }

    function move(by: int): void {
        const real = root.parts.filter(p => !p.free);
        const next = real[Math.max(0, Math.min(real.length - 1, real.findIndex(p => p.device === root.model.picked) + by))];
        if (next) {
            root.model.picked = next.device;
            list.positionViewAtIndex(root.parts.indexOf(next), ListView.Contain);
        }
    }

    function actions(p: var): var {
        return root.model.entries(p).filter(e => e && !e.off && e.act);
    }

    focus: true
    Component.onCompleted: form.names.forceActiveFocus()
    Keys.onPressed: event => {
        if (event.key === Qt.Key_Escape)
            root.look.frame.askClose();
        else if (event.key === Qt.Key_Down)
            root.move(1);
        else if (event.key === Qt.Key_Up)
            root.move(-1);
        else
            return;
        event.accepted = true;
    }

    Parts.Form {
        id: form

        anchors.fill: parent
        ui: root
        win: root.look.frame
        tr: text => root.model.tr(text)
        searches: false
        entries: root.model.disks.length ? root.model.disks.map((d, i) => ({
                    id: d.device,
                    word: root.wordOf(d, i)
                })) : [{
                id: "",
                word: root.model.tr("Disks")
            }]
        current: root.disk?.device ?? ""
        headline: root.disk ? [root.disk.name || root.disk.device, root.model.size(root.disk.size), root.disk.bus].filter(Boolean).join(" · ") : root.model.name
        onPicked: id => root.chosen = id
        onEntered: {
            list.forceActiveFocus();
            if (!root.parts.some(p => p.device === root.model.picked))
                root.move(1);
        }
        onBackAsked: root.look.frame.askClose()

        tools: Parts.Pill {
            ui: root
            visible: root.model.tools.length > 0
            text: root.model.tr("Open the partition program")
            onClicked: Quickshell.execDetached([root.model.tools[0]])
        }

        Row {
            id: dots

            readonly property int count: 60
            readonly property real sum: root.parts.reduce((n, p) => n + p.size, 0)
            readonly property var owners: {
                const ends = [];
                let so = 0;
                for (const p of root.parts)
                    ends.push(so += p.size);
                return Array.from({
                    length: dots.count
                }, (_, i) => ends.findIndex(e => e >= (i + 0.5) / dots.count * dots.sum));
            }

            y: Math.max(24, (parent.height - 40 - 86 * root.parts.length) / 2 - 24)
            visible: root.parts.length > 0
            spacing: (parent.width - count * 10) / (count - 1)

            Repeater {
                model: dots.count

                Rectangle {
                    required property int index
                    readonly property int owner: dots.owners[index] ?? -1
                    readonly property var part: root.parts[owner] ?? null

                    width: 10
                    height: 10
                    radius: 5
                    color: part && !part.free && part.device === root.model.picked ? root.point : part ? root.shadeOf(part, owner) : root.line
                }
            }
        }

        ListView {
            id: list

            y: dots.y + 40
            width: parent.width
            height: parent.height - y
            visible: root.parts.length > 0
            clip: true
            spacing: 10
            boundsBehavior: Flickable.StopAtBounds
            keyNavigationEnabled: false
            activeFocusOnTab: true
            model: root.parts
            ScrollBar.vertical: Parts.Bar {
                ui: root
            }

            delegate: Rectangle {
                id: row

                required property var modelData
                required property int index
                readonly property bool free: modelData.free === true
                readonly property bool open: !free && root.model.picked === modelData.device
                readonly property real used: root.share(modelData)

                width: list.width - 14
                height: open ? 84 + keys.height + 16 : 76
                radius: 32
                color: open || over.hovered && !free ? root.hover : root.card
                Accessible.role: Accessible.ListItem
                Accessible.name: name.text
                Accessible.selected: open

                HoverHandler {
                    id: over
                }

                TapHandler {
                    enabled: !row.free
                    onTapped: {
                        list.forceActiveFocus();
                        root.model.picked = row.open ? "" : row.modelData.device;
                    }
                }

                Rectangle {
                    x: 28
                    y: 33
                    width: 10
                    height: 10
                    radius: 5
                    color: row.open ? root.point : root.shadeOf(row.modelData, row.index)
                }

                Parts.Words {
                    id: name

                    x: 58
                    y: 17
                    width: figure.x - x - 20
                    ui: root
                    size: 17
                    color: row.free ? root.dim : root.text
                    text: row.free ? root.model.tr("Unallocated") : root.model.called(row.modelData)
                }

                Parts.Words {
                    x: 58
                    y: 43
                    width: figure.x - x - 20
                    ui: root
                    mono: true
                    size: 12
                    color: root.dim
                    text: row.free ? "" : [row.modelData.fs, root.model.status(row.modelData), ...row.modelData.mounts].filter(Boolean).join(" · ")
                }

                Column {
                    id: figure

                    x: row.width - width - 28
                    y: 16
                    width: 210
                    spacing: 9

                    Parts.Digits {
                        ui: root
                        size: 24
                        color: row.free ? root.dim : root.text
                        text: root.model.size(row.modelData.size)
                    }

                    Row {
                        visible: row.used >= 0
                        spacing: 4

                        Repeater {
                            model: 20

                            Rectangle {
                                required property int index

                                width: 6
                                height: 6
                                radius: 3
                                color: index < Math.round(row.used * 20) ? row.used >= 0.9 ? root.red : root.text : root.quiet
                            }
                        }
                    }
                }

                Flow {
                    id: keys

                    visible: row.open
                    x: 58
                    y: 84
                    width: row.width - 86
                    spacing: 8

                    Repeater {
                        model: row.open ? root.actions(row.modelData) : []

                        Parts.Pill {
                            required property var modelData

                            ui: root
                            enabled: !root.model.working
                            current: modelData.checked === true
                            text: modelData.text
                            activeFocusOnTab: true
                            border.width: activeFocus ? 2 : current ? 0 : 1
                            Keys.onReturnPressed: modelData.act()
                            Keys.onSpacePressed: modelData.act()
                            onClicked: modelData.act()
                        }
                    }
                }
            }
        }

        Parts.Words {
            anchors.centerIn: parent
            width: Math.min(460, parent.width)
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            visible: root.parts.length === 0
            ui: root
            size: 15
            color: root.dim
            text: !root.model.loaded ? root.model.tr("Reading the disks...") : root.model.failed !== "" ? root.model.tr("The disks cannot be read. This needs the service UDisks2 (package udisks2).") + "\n" + root.model.failed : root.model.disks.length ? root.model.tr("Nothing is on this disk") : root.model.tr("No disks found")
        }
    }
}
