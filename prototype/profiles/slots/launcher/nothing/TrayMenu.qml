// SPDX-License-Identifier: GPL-3.0-or-later
// From: upstream/glyph-rice/config/quickshell/glyph/launcher/Launcher.qml (`menu`)
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "../../../styles/nothing/glyph"

Rectangle {
    id: root

    property bool shown: false
    property bool hot: false
    property var peek: null
    property var sub: []
    property real stageWidth: 0
    property real stageHeight: 0
    property real mt: root.shown ? 1 : 0

    property int current: -1

    readonly property var trayMenu: root.peek?.tray?.menu ?? null
    readonly property var entries: root.peek?.entries ?? null
    readonly property real below: (root.peek?.y ?? 0) + 6
    readonly property real above: (root.peek?.top ?? 0) - 6
    readonly property bool up: rows.height + 20 > root.stageHeight - root.below - 8 && root.above > root.stageHeight - root.below
    readonly property bool held: root.hot || over.hovered

    signal away
    signal done

    function step(by: int): void {
        root.current = (Math.max(root.current, by > 0 ? -1 : 0) + by + root.entries.length) % root.entries.length;
    }

    function press(entry: var): void {
        entry.triggered();
        if (entry.stays)
            root.away();
        else
            root.done();
    }

    Behavior on mt { enabled: Theme.moving; NumberAnimation { duration: Theme.t; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.glide } }

    visible: root.mt > 0 && root.height > 20
    x: Math.max(20, Math.min(root.stageWidth - root.width - 20, (root.peek?.x ?? 0) - root.width / 2))
    y: root.up ? root.above - root.height - 12 * (1 - root.mt) : root.below + 12 * (1 - root.mt)
    width: 320
    height: Math.max(0, Math.min(rows.height + 20, (root.up ? root.above : root.stageHeight - root.below) - 8))
    opacity: root.mt
    radius: Theme.corner(28)
    color: Theme.s2
    border { width: 1; color: Theme.s3 }
    clip: true

    onTrayMenuChanged: root.sub = []
    onEntriesChanged: root.current = -1
    onSubChanged: body.contentY = 0
    onHeldChanged: {
        if (!root.held && !root.entries)
            leave.restart();
    }

    Timer {
        id: leave

        interval: 300
        onTriggered: {
            if (!root.held && !root.entries)
                root.away();
        }
    }

    MouseArea {
        anchors.fill: parent
    }

    HoverHandler {
        id: over
    }

    QsMenuOpener {
        id: opener

        menu: root.mt > 0 ? root.trayMenu : null
    }

    QsMenuOpener {
        id: subOpener

        menu: opener.menu && root.sub.length ? root.sub[root.sub.length - 1] : null
    }

    Flickable {
        id: body

        anchors { fill: parent; margins: 10 }
        clip: true
        contentHeight: rows.height
        boundsBehavior: Flickable.StopAtBounds

        Column {
            id: rows

            width: body.width

            Item {
                visible: root.sub.length > 0
                width: rows.width
                height: 40

                Icon { x: 12; anchors.verticalCenter: parent.verticalCenter; text: "\u{F0141}"; color: Theme.grey }
                Lb { x: 38; anchors.verticalCenter: parent.verticalCenter; text: Theme.services?.i18n?.tr("back") ?? "back"; px: 11 }
                Tap { activeFocusOnTab: false; onTapped: root.sub = root.sub.slice(0, -1) }
            }

            Repeater {
                model: root.entries ?? (subOpener.menu ? subOpener.children : opener.children)

                Item {
                    id: row

                    required property var modelData
                    required property int index
                    readonly property bool line: Boolean(row.modelData.isSeparator)
                    readonly property bool on: row.modelData.checkState === Qt.Checked

                    width: rows.width
                    height: row.line ? 13 : 40

                    Rectangle { visible: row.line; anchors.centerIn: parent; width: parent.width - 28; height: 1; color: Theme.s3 }

                    Rectangle {
                        visible: Boolean(root.entries) && root.current === row.index
                        anchors.fill: parent
                        radius: height / 2
                        color: Theme.s3
                    }

                    Text {
                        visible: !row.line
                        anchors { left: parent.left; leftMargin: 16; right: parent.right; rightMargin: 40; verticalCenter: parent.verticalCenter }
                        textFormat: Text.PlainText
                        elide: Text.ElideRight
                        text: row.modelData.text
                        font { family: Theme.ui; pixelSize: 15 }
                        color: row.modelData.enabled ? Theme.fg : Theme.mute
                    }

                    Icon {
                        visible: Boolean(row.modelData.hasChildren)
                        anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
                        text: "\u{F0142}"
                        color: Theme.grey
                    }

                    Rectangle {
                        visible: !root.entries && row.modelData.buttonType !== QsMenuButtonType.None && !row.modelData.hasChildren
                        anchors { right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter }
                        width: 12
                        height: 12
                        radius: 6
                        color: row.on ? Theme.fg : "transparent"
                        border { width: 1.5; color: row.on ? Theme.fg : Theme.mute }
                    }

                    Tap {
                        activeFocusOnTab: false
                        visible: !row.line
                        enabled: !row.line && row.modelData.enabled
                        onTapped: {
                            if (row.modelData.hasChildren) {
                                root.sub = root.sub.concat([row.modelData]);
                                return;
                            }
                            root.press(row.modelData);
                        }
                    }
                }
            }
        }
    }
}
