// SPDX-License-Identifier: GPL-3.0-or-later
// A menu at a place of the bar: entries of slots/bar/menu.js. The default style uses it too, with its colours.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell

LazyLoader {
    id: root

    required property var pal
    property var model: []
    property Item anchorItem: null
    // In the anchor item; the menu opens away from the edge the bar is on
    property point at: Qt.point(0, 0)
    property string side: "top" // "left"

    function open(item: Item, x: real, y: real, entries: var): void {
        root.active = false;
        root.anchorItem = item;
        root.at = Qt.point(x, y);
        root.model = entries;
        root.active = true;
    }

    // qmllint disable uncreatable-type
    PopupWindow {
        // qmllint enable uncreatable-type
        id: win

        property int current: -1

        function step(by: int): void {
            for (let n = 0, i = win.current; n < root.model.length; n++) {
                i = (i + by + root.model.length) % root.model.length;
                if (!root.model[i].type) {
                    win.current = i;
                    return;
                }
            }
        }

        function pick(index: int): void {
            const act = root.model[index]?.action;
            root.active = false;
            act?.();
        }

        visible: true
        grabFocus: true
        color: "transparent"
        implicitWidth: card.width
        implicitHeight: card.height
        onVisibleChanged: {
            if (!visible)
                Qt.callLater(() => root.active = false);
        }

        anchor {
            // qmllint disable incompatible-type
            item: root.anchorItem
            rect: Qt.rect(root.at.x, root.at.y, 1, 1)
            edges: Edges.Bottom | Edges.Right
            gravity: root.side === "left" ? Edges.Right | Edges.Bottom : Edges.Bottom
            adjustment: PopupAdjustment.Slide
            // qmllint enable incompatible-type
        }

        Rectangle {
            id: card

            // As wide as the longest entry; the rows follow the card, so they cannot tell it
            property real longest: 0

            width: Math.max(220, longest + 16)
            height: rows.height + 16
            radius: 20
            color: root.pal.s1
            border.width: 1
            border.color: root.pal.s3
            focus: true
            Keys.onEscapePressed: root.active = false
            Keys.onUpPressed: win.step(-1)
            Keys.onDownPressed: win.step(1)
            Keys.onReturnPressed: win.pick(win.current)

            Column {
                id: rows

                x: 8
                y: 8

                Repeater {
                    model: root.model

                    Item {
                        id: row

                        required property var modelData
                        required property int index
                        readonly property bool line: row.modelData.type === "separator"

                        width: card.width - 16
                        implicitWidth: row.line ? 0 : (root.pal.letters ? words : label).implicitWidth + 48
                        height: row.line ? 9 : 34
                        onImplicitWidthChanged: card.longest = Math.max(card.longest, implicitWidth)

                        Rectangle {
                            visible: row.line
                            anchors.centerIn: parent
                            width: parent.width - 24
                            height: 1
                            color: root.pal.s3
                        }

                        Rectangle {
                            anchors.fill: parent
                            visible: !row.line && win.current === row.index
                            radius: 12
                            color: root.pal.s3
                        }

                        GlyphLabel {
                            id: label

                            visible: !row.line && !root.pal.letters
                            x: 12
                            anchors.verticalCenter: parent.verticalCenter
                            text: row.modelData.text ?? ""
                            color: root.pal.fg
                            px: 12
                        }
                        // Whoever brings letters of its own (the default style) keeps them
                        Text {
                            id: words

                            visible: !row.line && Boolean(root.pal.letters)
                            x: 12
                            anchors.verticalCenter: parent.verticalCenter
                            text: visible ? row.modelData.text ?? "" : ""
                            textFormat: Text.PlainText
                            color: root.pal.fg
                            font: root.pal.letters ?? label.font
                        }

                        Rectangle {
                            visible: row.modelData.checked === true
                            anchors.verticalCenter: parent.verticalCenter
                            x: parent.width - 18
                            width: 6
                            height: 6
                            radius: 3
                            color: root.pal.accent
                        }

                        MouseArea {
                            anchors.fill: parent
                            enabled: !row.line
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onEntered: win.current = row.index
                            onClicked: win.pick(row.index)
                        }
                    }
                }
            }
        }
    }
}
