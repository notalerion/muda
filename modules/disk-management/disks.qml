//@ pragma UseQApplication
//@ pragma AppId muda-disk-management
//@ pragma ShellId muda-disk-management
// SPDX-License-Identifier: GPL-3.0-or-later
// Disk Management: the volumes above, the disks as bars below.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls.Basic
import Quickshell
import "kit"
import "nothing" as Nothing

ShellRoot {
    DiskState {
        id: engine

        systemName: face.item?.rootName ?? tr("Local Disk (C:)")
        onAsked: what => question.ask(what)
    }

    Frame {
        id: window

        readonly property var columns: [[tr("Volume"), 0.24], [tr("Layout"), 0.09], [tr("File System"), 0.13], [tr("Status"), 0.22], [tr("Capacity"), 0.11], [tr("Free Space"), 0.11], [tr("% Free"), 0.1]]
        readonly property color sheet: window.look.shade("content", "#1f1f1f", "#ffffff")
        readonly property color edge: window.look.shade("stroke", "#3d3d3d", "#d0d0d0")
        readonly property color primary: window.look.shade("accent", "#3a6ea5", "#00007f")
        readonly property color empty: window.look.ownGround ? window.off : dark ? "#7a7a7a" : "#000000"

        function menuAt(item: var, x: real, y: real, list: var): void {
            const at = item.mapToItem(window.overlay, x, y);
            menu.entries = list;
            menu.popup(at.x, at.y);
        }

        name: engine.title
        appId: "muda-disk-management"
        iconName: "drive-harddisk"
        readonly property bool dotted: look.dots

        titleShown: !dotted && look.ownTitle
        fullscreen: face.item?.whole ?? false
        implicitWidth: 960
        implicitHeight: 640
        minimumSize: Qt.size(640, 420)

        Look {
            id: look

            frame: window
        }

        Loader {
            id: face

            anchors.fill: parent
            active: window.dotted
            focus: active
            Component.onCompleted: setSource("nothing/Face.qml", { model: engine, look: look })
            onLoaded: (item as Item).forceActiveFocus()
        }

        FocusScope {
            anchors.fill: parent
            visible: !window.dotted
            focus: visible
            Keys.onPressed: event => {
                if (event.key === Qt.Key_F5)
                    engine.read();
            }

            TitleBar {
                visible: !window.titleShown
                width: parent.width
                height: 32
                ui: window
                win: window
                tr: window.tr
                captions: window.shownCaptions
                close: () => window.askClose()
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
                        window.menuAt(actionButton, 0, height, [
                            { text: window.tr("Refresh"), key: "F5", act: () => engine.read() },
                            ...(engine.tools.length ? [{ text: window.tr("Open the partition program"), act: () => engine.openTool() }] : []),
                            ...(engine.chosen ? [null, ...engine.entries(engine.chosen)] : [])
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
                    model: KeyedRows {
                        objectProp: "device"
                        rows: engine.volumes
                    }
                    ScrollBar.vertical: ScrollBar {}

                    delegate: Rectangle {
                        id: line

                        required property var modelData
                        readonly property real spare: engine.left(modelData)
                        readonly property var cells: [engine.called(modelData), window.tr("Simple"), modelData.fs, engine.status(modelData), engine.size(modelData.size), engine.room(modelData), spare < 0 ? "" : `${Math.round(100 * spare)} %`]

                        width: ListView.view.width
                        height: 24
                        color: engine.picked === modelData.device ? Qt.alpha(window.accentColor, 0.25) : lineMouse.containsMouse ? window.hover : "transparent"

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
                                engine.picked = line.modelData.device;
                                if (mouse.button === Qt.RightButton)
                                    window.menuAt(line, mouse.x, mouse.y, engine.entries(line.modelData));
                            }
                            onDoubleClicked: mouse => {
                                if (mouse.button === Qt.LeftButton)
                                    engine.properties(line.modelData);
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
                    id: emptyWords

                    anchors.centerIn: parent
                    width: parent.width - 40
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.Wrap
                    ui: window
                    color: window.dim
                    size: 14
                    text: engine.emptyText
                }

                Push {
                    z: 1
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.top: emptyWords.bottom
                    anchors.topMargin: 16
                    visible: engine.failed !== ""
                    ui: window
                    text: window.tr("Try again")
                    onClicked: engine.read()
                }

                ListView {
                    anchors.fill: parent
                    anchors.margins: 1
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    model: KeyedRows {
                        objectProp: "device"
                        rows: engine.disks
                    }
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
                                    text: engine.diskName(disk.modelData, disk.index)
                                }
                                Words {
                                    width: parent.width
                                    ui: window
                                    text: disk.modelData.kind === "removable" ? window.tr("Removable") : window.tr("Basic")
                                }
                                Words {
                                    width: parent.width
                                    ui: window
                                    text: engine.size(disk.modelData.size)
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
                                        window.menuAt(this, mouse.x, mouse.y, [engine.format(disk.modelData), null, { text: window.tr("Properties"), act: () => engine.diskProperties(disk.modelData) }]);
                                }
                            }
                        }

                        Row {
                            x: 130
                            y: 6
                            spacing: 4

                            Repeater {
                                model: KeyedRows {
                                    objectProp: "device"
                                    rows: disk.modelData.parts
                                }

                                Rectangle {
                                    id: part

                                    required property var modelData
                                    readonly property bool chosen: !modelData.free && engine.picked === modelData.device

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
                                            text: engine.called(part.modelData)
                                        }
                                        Words {
                                            width: parent.width
                                            ui: window
                                            text: `${engine.size(part.modelData.size)} ${part.modelData.fs}`
                                        }
                                        Words {
                                            width: parent.width
                                            ui: window
                                            text: part.modelData.free ? engine.called(part.modelData) : engine.status(part.modelData)
                                        }
                                    }
                                    MouseArea {
                                        id: partMouse

                                        anchors.fill: parent
                                        hoverEnabled: true
                                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                                        onClicked: mouse => {
                                            engine.picked = part.modelData.device;
                                            if (mouse.button === Qt.RightButton)
                                                window.menuAt(part, mouse.x, mouse.y, engine.entries(part.modelData));
                                        }
                                        onDoubleClicked: mouse => {
                                            if (mouse.button === Qt.LeftButton && !part.modelData.free)
                                                engine.properties(part.modelData);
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
