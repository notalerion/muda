// SPDX-License-Identifier: GPL-3.0-or-later
// From: upstream/glyph-rice/config/quickshell/glyph/prefs/Pick.qml (GPL-3.0); the list of many choices is ours in its form
pragma ComponentBehavior: Bound

import QtQuick
import ".."

PillRow {
    id: root

    property bool expanded: false
    property bool upward: false
    property int pointed: -1

    readonly property string labelText: String(root.control?.label ?? "")
    readonly property var items: Array.from(root.control?.menuItems ?? [])
    readonly property int current: root.items.indexOf(root.control?.active ?? null)
    readonly property string displayText: root.current >= 0 ? root.textOf(root.current) : String(root.control?.fallbackText ?? "")

    readonly property int mostSegments: 5
    readonly property real segment: Math.max(104, ...root.items.map(i => root.span(String(i?.text ?? "")) + 30))
    readonly property real headWidth: root.labelText === "" ? 2 : root.span(root.labelText) + 42
    readonly property real segmentsWidth: root.headWidth + root.items.length * root.segment + 8
    readonly property bool segmented: root.items.length > 1 && root.items.length <= root.mostSegments && root.segmentsWidth <= root.room
        && (root.current >= 0 || root.displayText === "")

    function textOf(index: int): string {
        return String(root.items[index]?.text ?? "");
    }

    function choose(index: int): void {
        root.expanded = false;
        const item = root.items[index];
        if (item !== undefined && typeof root.control?.selected === "function")
            root.control.selected(item);
    }

    function onKey(event: var): void {
        const count = root.items.length;
        const enter = [Qt.Key_Return, Qt.Key_Enter, Qt.Key_Space].includes(event.key);
        event.accepted = true;
        if (root.segmented && event.key === Qt.Key_Left)
            root.choose((Math.max(root.current, 0) + count - 1) % count);
        else if (root.segmented && (event.key === Qt.Key_Right || event.key === Qt.Key_Space))
            root.choose((root.current + 1) % count);
        else if (!root.segmented && enter && !root.expanded)
            root.expanded = true;
        else if (root.expanded && enter)
            root.choose(root.pointed);
        else if (root.expanded && event.key === Qt.Key_Escape)
            root.expanded = false;
        else if (root.expanded && event.key === Qt.Key_Down)
            root.pointed = Math.min(count - 1, root.pointed + 1);
        else if (root.expanded && event.key === Qt.Key_Up)
            root.pointed = Math.max(0, root.pointed - 1);
        else
            event.accepted = false;
    }

    onExpandedChanged: {
        if (!root.expanded)
            return;
        root.pointed = root.current;
        const below = flyout.parent.mapToItem(null, 0, root.pill.height + flyout.height).y;
        const above = flyout.parent.mapToItem(null, 0, -flyout.height).y;
        root.upward = Boolean(root.control?.menuOnTop) || (below > root.Window.height * 0.88 && above > 0);
        keys.forceActiveFocus();
    }

    pillWidth: root.segmented ? root.segmentsWidth : root.headWidth + Math.min(420, Math.max(104, root.span(root.displayText) + 30)) + 60
    note: String(root.control?.subtext ?? "")
    usable: root.control?.enabled ?? true
    over: !root.segmented && area.containsMouse
    down: !root.segmented && area.pressed
    focused: keys.activeFocus

    Item {
        id: keys

        anchors.fill: parent
        activeFocusOnTab: root.usable
        Accessible.role: Accessible.ComboBox
        Accessible.name: `${root.labelText} ${root.displayText}`
        Keys.onPressed: event => root.onKey(event)
        onActiveFocusChanged: {
            if (!activeFocus)
                root.expanded = false;
        }
    }

    MouseArea {
        id: area

        anchors.fill: parent
        enabled: !root.segmented && root.usable
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.expanded = !root.expanded
    }

    GlyphLabel {
        id: head

        x: 28
        width: Math.min(implicitWidth, parent.width - 200)
        anchors.verticalCenter: parent.verticalCenter
        text: root.labelText
        elide: Text.ElideRight
        color: root.focused ? root.fg : root.grey
    }

    Rectangle {
        visible: root.segmented && root.current >= 0
        x: root.headWidth + root.current * root.segment + 2
        y: 6
        width: root.segment
        height: parent.height - 12
        radius: height / 2
        color: root.fg

        Behavior on x {
            NumberAnimation {
                duration: Motion.glide
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Motion.enter
            }
        }
    }

    Repeater {
        model: root.segmented ? root.items.length : 0

        GlyphLabel {
            id: part

            required property int index

            x: root.headWidth + part.index * root.segment + 2
            width: root.segment
            height: root.pill.height
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            text: root.textOf(part.index)
            color: part.index === root.current ? root.ink : partArea.containsMouse ? root.fg : root.grey

            MouseArea {
                id: partArea

                anchors.fill: parent
                enabled: root.usable
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.choose(part.index)
            }
        }
    }

    GlyphLabel {
        visible: !root.segmented
        anchors.left: head.right
        anchors.leftMargin: root.labelText === "" ? 0 : 18
        anchors.right: arrow.left
        anchors.rightMargin: 12
        anchors.verticalCenter: parent.verticalCenter
        text: root.displayText
        elide: Text.ElideRight
        color: root.fg
    }

    Rectangle {
        id: arrow

        visible: !root.segmented
        anchors.right: parent.right
        anchors.rightMargin: 6
        y: 6
        width: 52
        height: 52
        radius: 26
        color: root.expanded ? root.fg : root.s3

        SettingsIcon {
            anchors.centerIn: parent
            name: "chevron_down"
            size: 16
            color: root.expanded ? root.ink : root.fg
        }
    }

    Rectangle {
        id: flyout

        readonly property int rowHeight: 48

        visible: root.expanded && root.items.length > 0
        z: 50
        x: Math.min(0, root.room - width)
        y: root.upward ? -height - 8 : parent.height + 8
        width: Math.max(parent.width, 300)
        height: Math.min(7, Math.max(1, root.items.length)) * flyout.rowHeight + 12
        radius: 30
        color: root.s1
        border.width: 1
        border.color: root.s3

        MouseArea {
            anchors.fill: parent
        }

        ListView {
            anchors.fill: parent
            anchors.margins: 6
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            model: root.expanded ? root.items.length : 0
            currentIndex: root.pointed
            highlightMoveDuration: 0

            delegate: Rectangle {
                id: option

                required property int index
                readonly property bool chosen: option.index === root.current

                width: ListView.view.width
                height: flyout.rowHeight
                radius: height / 2
                color: option.chosen ? root.fg : optionArea.pressed ? root.s3 : optionArea.containsMouse ? root.s2 : "transparent"
                border.width: option.index === root.pointed && !option.chosen ? 2 : 0
                border.color: root.fg

                GlyphLabel {
                    x: 22
                    width: parent.width - 60
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.textOf(option.index)
                    elide: Text.ElideRight
                    color: option.chosen ? root.ink : optionArea.containsMouse || option.index === root.pointed ? root.fg : root.grey
                }
                Rectangle {
                    visible: option.chosen
                    anchors.right: parent.right
                    anchors.rightMargin: 18
                    anchors.verticalCenter: parent.verticalCenter
                    width: 10
                    height: 10
                    radius: 5
                    color: option.index === root.pointed ? root.accent : root.ink
                }
                MouseArea {
                    id: optionArea

                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.choose(option.index)
                }
            }
        }
    }
}
