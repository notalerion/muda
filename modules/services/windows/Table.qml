// SPDX-License-Identifier: GPL-3.0-or-later
// List with columns as in Task Manager: heads that sort, group heads, rows of 28 px, tinted numbers.
// rows: ids, or "#Heading". cell(id, column) gives { text, glyph, ink (of the glyph), color, heat, picture, badge }.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls.Basic
import Quickshell
import "../kit" as Kit

Item {
    id: root

    property var ui: null
    property var columns: []            // { id, title, width, right, sorts }
    property var rows: []
    property var cell: null
    property string selected: ""
    property string sortBy: ""
    property bool descending: false
    property var nameOf: id => id
    property bool keyed: false          // the keyboard moved last
    signal sorted(column: string)
    signal picked(id: string)
    signal used(id: string)
    signal menuAsked(id: string, item: var, x: real, y: real)
    signal moved(step: int)

    function show(): void {
        const at = root.rows.indexOf(root.selected);
        if (at >= 0)
            list.positionViewAtIndex(at, ListView.Contain);
    }

    function askMenu(): void {
        const at = root.rows.indexOf(root.selected);
        const item = at < 0 ? null : list.itemAtIndex(at);
        if (item)
            root.menuAsked(root.selected, item, 48, item.height);
    }

    onSelectedChanged: Qt.callLater(root.show)
    activeFocusOnTab: true
    Accessible.role: Accessible.Table
    onActiveFocusChanged: if (!activeFocus) keyed = false
    Keys.onPressed: event => {
        root.keyed = true;
        const page = Math.max(1, Math.floor(list.height / 28) - 1);
        const step = ({ [Qt.Key_Down]: 1, [Qt.Key_Up]: -1, [Qt.Key_PageDown]: page, [Qt.Key_PageUp]: -page, [Qt.Key_End]: 100000, [Qt.Key_Home]: -100000 })[event.key];
        if (step !== undefined && !event.modifiers)
            root.moved(step);
        else if (event.key === Qt.Key_Menu || event.key === Qt.Key_F10 && event.modifiers & Qt.ShiftModifier)
            root.askMenu();
        else if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter) && root.selected)
            root.used(root.selected);
        else
            return;
        event.accepted = true;
    }

    Item {
        id: head

        width: parent.width
        height: 35

        Row {
            Repeater {
                model: root.columns

                Rectangle {
                    id: title

                    required property var modelData
                    required property int index
                    readonly property bool current: root.sortBy === modelData.id

                    width: modelData.width
                    height: 34
                    color: headMouse.containsMouse && modelData.sorts ? (headMouse.pressed ? root.ui.pressed : root.ui.hover) : "transparent"
                    Accessible.role: Accessible.ColumnHeader
                    Accessible.name: modelData.title
                    Accessible.onPressAction: if (modelData.sorts) root.sorted(modelData.id)

                    Glyph {
                        visible: title.current
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: 1
                        ui: root.ui
                        size: 9
                        name: root.descending ? "chevron-down" : "chevron-up"
                        color: root.ui.dim
                    }

                    Kit.Words {
                        x: title.modelData.right ? parent.width - width - 8 : title.index ? 8 : 16
                        y: 13
                        width: Math.min(implicitWidth, parent.width - 12)
                        ui: root.ui
                        color: root.ui.dim
                        text: title.modelData.title
                    }

                    Rectangle {
                        anchors.right: parent.right
                        width: 1
                        height: parent.height
                        color: root.ui.line
                    }

                    MouseArea {
                        id: headMouse

                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: if (title.modelData.sorts) root.sorted(title.modelData.id)
                    }
                }
            }
        }

        Rectangle {
            anchors.bottom: parent.bottom
            width: parent.width
            height: 1
            color: root.ui.line
        }
    }

    ListView {
        id: list

        anchors.top: head.bottom
        anchors.bottom: parent.bottom
        width: parent.width
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        reuseItems: true
        model: ScriptModel {
            values: root.rows
        }
        ScrollBar.vertical: Kit.Bar {
            ui: root.ui
        }

        delegate: Rectangle {
            id: row

            required property string modelData
            required property int index
            readonly property bool heading: modelData.startsWith("#")
            readonly property bool current: !heading && modelData === root.selected

            width: list.width
            height: heading ? 40 : 28
            color: heading ? "transparent" : current ? root.ui.selection : rowMouse.containsMouse ? root.ui.hover : "transparent"
            Accessible.role: heading ? Accessible.Heading : Accessible.Row
            Accessible.name: heading ? modelData.slice(1) : root.nameOf(modelData)
            Accessible.selected: current
            Accessible.onPressAction: if (!heading) root.picked(modelData)

            Kit.Words {
                visible: row.heading
                x: 16
                y: 14
                ui: root.ui
                size: 15
                text: row.heading ? row.modelData.slice(1) : ""
            }

            Row {
                visible: !row.heading

                Repeater {
                    model: root.columns

                    Rectangle {
                        id: box

                        required property var modelData
                        required property int index
                        readonly property var what: row.heading ? ({}) : root.cell(row.modelData, modelData.id) ?? ({})
                        readonly property int inset: (what.picture ? 40 : index ? 8 : 16) + (what.glyph ? 22 : 0)

                        width: modelData.width
                        height: row.height
                        color: what.heat !== undefined && !row.current ? root.ui.heat[what.heat] : "transparent"

                        Image {
                            visible: Boolean(box.what.picture)
                            x: 16
                            y: 6
                            width: 16
                            height: 16
                            sourceSize: Qt.size(32, 32)
                            mipmap: true
                            asynchronous: String(source).startsWith("file:") // image://icon/ only in the main thread: QIcon
                            source: box.what.picture ?? ""
                        }

                        Glyph {
                            visible: Boolean(box.what.glyph)
                            x: box.inset - 22
                            anchors.verticalCenter: parent.verticalCenter
                            ui: root.ui
                            size: 14
                            name: box.what.glyph ?? ""
                            color: box.what.ink ?? box.what.color ?? root.ui.text
                        }

                        Kit.Words {
                            id: words

                            x: box.modelData.right ? parent.width - width - 8 : box.inset
                            width: Math.min(implicitWidth, parent.width - box.inset - 6 - (mark.visible ? 18 : 0))
                            anchors.verticalCenter: parent.verticalCenter
                            ui: root.ui
                            text: box.what.text ?? ""
                            color: box.what.color ?? root.ui.text
                        }

                        Glyph {
                            id: mark

                            visible: Boolean(box.what.badge)
                            x: words.x + words.width + 7
                            anchors.verticalCenter: parent.verticalCenter
                            ui: root.ui
                            size: 11
                            name: box.what.badge ?? ""
                            color: root.ui.dim
                        }

                        Rectangle {
                            anchors.right: parent.right
                            width: 1
                            height: parent.height
                            color: root.ui.line
                        }
                    }
                }
            }

            // Keyboard focus
            Rectangle {
                anchors.fill: parent
                visible: row.current && root.activeFocus && root.keyed
                color: "transparent"
                border.color: root.ui.strokeStrong
            }

            MouseArea {
                id: rowMouse

                anchors.fill: parent
                enabled: !row.heading
                hoverEnabled: true
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                onPressed: mouse => {
                    root.keyed = false;
                    root.forceActiveFocus(Qt.MouseFocusReason);
                    root.picked(row.modelData);
                }
                onClicked: mouse => {
                    if (mouse.button === Qt.RightButton)
                        root.menuAsked(row.modelData, row, mouse.x, mouse.y);
                }
                onDoubleClicked: mouse => {
                    if (mouse.button === Qt.LeftButton)
                        root.used(row.modelData);
                }
            }
        }
    }
}
