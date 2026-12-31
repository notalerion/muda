// SPDX-License-Identifier: GPL-3.0-or-later
// Context menu of Windows 11 that also works with the keyboard. entries: { text, checked, off, act }, or null for a line
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls.Basic
import "../kit" as Kit

Popup {
    id: root

    property var ui: null
    property var entries: []
    property int at: -1
    readonly property real longest: Math.max(0, ...entries.map(e => ruler.advanceWidth(e?.text ?? "")))
    readonly property bool marks: entries.some(e => e?.checked !== undefined)

    function popup(px: real, py: real): void {
        const tall = 8 + root.entries.reduce((n, e) => n + (e ? 30 : 9), 0);
        root.at = -1;
        root.x = Math.max(4, Math.min(px, parent.width - width - 4));
        // Over the place when there is no room below it
        root.y = py + tall + 4 <= parent.height ? py : Math.max(4, py - tall);
        root.open();
    }

    function step(by: int): void {
        const n = root.entries.length;
        let next = root.at < 0 && by < 0 ? 0 : root.at;
        for (let i = 0; i < n; i++) {
            next = (next + by + n) % n;
            if (root.entries[next] && !root.entries[next].off)
                break;
        }
        root.at = next;
    }

    function use(index: int): void {
        const entry = root.entries[index];
        if (!entry || entry.off)
            return;
        root.close();
        entry.act();
    }

    width: Math.max(200, Math.min(320, longest + (marks ? 60 : 40)))
    padding: 4
    focus: true
    FontMetrics {
        id: ruler

        font.family: root.ui?.font ?? ""
        font.pixelSize: 14
    }
    enter: Transition {
        NumberAnimation {
            property: "opacity"
            from: 0
            to: 1
            duration: root.ui.time(83)
        }
    }

    background: Item {
        Rectangle {
            x: -1
            y: 2
            width: parent.width + 2
            height: parent.height + 2
            radius: 9
            color: root.ui.dark ? "#40000000" : "#18000000"
        }

        Rectangle {
            anchors.fill: parent
            radius: 8
            color: root.ui.menu
            border.color: root.ui.stroke
        }
    }

    contentItem: Column {
        focus: true
        Accessible.role: Accessible.PopupMenu
        Keys.onDownPressed: root.step(1)
        Keys.onUpPressed: root.step(-1)
        Keys.onReturnPressed: root.use(root.at)
        Keys.onEnterPressed: root.use(root.at)
        Keys.onSpacePressed: root.use(root.at)
        Keys.onEscapePressed: root.close()

        Repeater {
            model: root.entries

            Item {
                id: entry

                required property var modelData
                required property int index
                readonly property bool usable: modelData !== null && !modelData.off

                width: parent.width
                height: modelData ? 30 : 9
                Accessible.role: modelData ? Accessible.MenuItem : Accessible.Separator
                Accessible.name: modelData?.text ?? ""
                Accessible.checked: modelData?.checked ?? false
                Accessible.onPressAction: root.use(index)

                Rectangle {
                    visible: !entry.modelData
                    x: -4
                    y: 4
                    width: parent.width + 8
                    height: 1
                    color: root.ui.stroke
                }

                Rectangle {
                    anchors.fill: parent
                    anchors.topMargin: 1
                    anchors.bottomMargin: 1
                    radius: 4
                    color: entry.usable && (entryMouse.containsMouse || root.at === entry.index) ? (entryMouse.pressed ? root.ui.pressed : root.ui.hover) : "transparent"
                }

                Glyph {
                    visible: entry.modelData?.checked ?? false
                    x: 11
                    anchors.verticalCenter: parent.verticalCenter
                    ui: root.ui
                    size: 12
                    name: "check"
                }

                Kit.Words {
                    x: root.marks ? 34 : 12
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - x - 10
                    ui: root.ui
                    size: 14
                    text: entry.modelData?.text ?? ""
                    color: entry.usable ? root.ui.text : root.ui.off
                }

                MouseArea {
                    id: entryMouse

                    anchors.fill: parent
                    hoverEnabled: true
                    onEntered: root.at = -1
                    onClicked: root.use(entry.index)
                }
            }
        }
    }
}
