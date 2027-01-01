// SPDX-License-Identifier: GPL-3.0-or-later
// Menu of Windows 11. entries: { text, key, icon, checked, off, act }, or null for a line.
// With `focus: true` the arrows and Enter work in it, and what had the keyboard loses it as long
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls.Basic

Popup {
    id: root

    property var ui: null
    property var entries: []
    property var shown: []
    property int at: -1
    readonly property real longest: Math.max(0, ...entries.map(e => ruler.advanceWidth(e?.text ?? "") + (e?.key ? ruler.advanceWidth(e.key) + 20 : 0)))
    readonly property bool marks: shown.some(e => e && (e.icon || e.checked !== undefined))

    function popup(px: real, py: real): void {
        const tall = 6 + root.entries.reduce((n, e) => n + (e ? 32 : 7), 0);
        root.at = -1;
        x = Math.max(4, Math.min(px, parent.width - width - 4));
        // Over the place when there is no room below it
        y = py + tall + 4 <= parent.height ? py : Math.max(4, py - tall);
        root.open();
    }

    function step(by: int): void {
        const n = root.shown.length;
        let next = root.at < 0 && by < 0 ? 0 : root.at;
        for (let i = 0; i < n; i++) {
            next = (next + by + n) % n;
            if (root.shown[next] && !root.shown[next].off)
                break;
        }
        root.at = next;
    }

    function use(index: int): void {
        const entry = root.shown[index];
        if (!entry || entry.off)
            return;
        root.close();
        entry.act?.();
    }

    onAboutToShow: root.shown = root.entries

    width: Math.max(220, Math.min(320, longest + 60))
    padding: 3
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
            color: root.ui?.look?.menuShadow ?? "transparent"
        }

        Rectangle {
            anchors.fill: parent
            radius: 8
            color: root.ui?.menu ?? "black"
            border.color: root.ui?.stroke ?? "black"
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
            model: root.visible ? root.shown : []

            Item {
                id: entry

                required property var modelData
                required property int index
                readonly property bool usable: modelData !== null && !modelData.off

                width: parent.width
                height: modelData ? 32 : 7
                Accessible.role: modelData ? Accessible.MenuItem : Accessible.Separator
                Accessible.name: modelData?.text ?? ""
                Accessible.checked: modelData?.checked ?? false
                Accessible.onPressAction: root.use(index)

                Rectangle {
                    visible: !entry.modelData
                    y: 3
                    width: parent.width
                    height: 1
                    color: root.ui.stroke
                }

                Rectangle {
                    anchors.fill: parent
                    anchors.margins: 1
                    radius: 4
                    color: entry.usable && (entryMouse.containsMouse || root.at === entry.index) ? entryMouse.pressed ? root.ui.pressed : root.ui.hover : "transparent"
                }

                Icon {
                    x: 11
                    anchors.verticalCenter: parent.verticalCenter
                    size: entry.modelData?.icon ? 16 : 12
                    name: entry.modelData?.icon ?? (entry.modelData?.checked ? "check" : "")
                    color: entry.usable ? root.ui.text : root.ui.off
                }

                Words {
                    x: root.marks ? 38 : 12
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - x - keys.implicitWidth - 20
                    ui: root.ui
                    size: 14
                    text: entry.modelData?.text ?? ""
                    color: entry.usable ? root.ui.text : root.ui.off
                }

                Words {
                    id: keys

                    anchors.right: parent.right
                    anchors.rightMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    ui: root.ui
                    text: entry.modelData?.key ?? ""
                    color: entry.usable ? root.ui.dim : root.ui.off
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
