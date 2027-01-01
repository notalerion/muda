// SPDX-License-Identifier: GPL-3.0-or-later
// From: upstream/glyph-rice/config/quickshell/glyph/prefs/Pick.qml (GPL-3.0); the list of many choices is ours in its form
pragma ComponentBehavior: Bound

import QtQuick
import ".."
import qs.pieces

PillRow {
    id: root

    property bool expanded: false
    property bool upward: false
    property int pointed: -1

    readonly property bool held: keys.activeFocus || search.activeFocus
    readonly property string labelText: String(root.control?.label ?? "")
    readonly property var items: Array.from(root.control?.menuItems ?? [])
    readonly property int current: root.items.indexOf(root.control?.active ?? null)
    readonly property string displayText: root.current >= 0 ? root.textOf(root.current) : String(root.control?.fallbackText ?? "")

    readonly property int searchedFrom: 9
    readonly property bool searched: root.items.length >= root.searchedFrom
    readonly property var shown: Find.find(root.items.map((item, index) => index), root.expanded ? search.text : "", root.textOf)

    readonly property int mostSegments: 5
    readonly property real segment: root.items.length > root.mostSegments ? 0 : Math.max(104, ...root.items.map(i => root.span(String(i?.text ?? "")) + 30))
    readonly property real headWidth: root.labelText === "" ? 2 : root.span(root.labelText) + 42
    readonly property real segmentsWidth: root.headWidth + root.items.length * root.segment + 8
    readonly property bool segmented: root.items.length > 1 && root.items.length <= root.mostSegments && root.segmentsWidth <= root.room
        && (root.current >= 0 || root.displayText === "")

    function textOf(index: int): string {
        return String(root.items[index]?.text ?? "");
    }

    function closeUnheld(): void {
        if (!root.held)
            root.expanded = false;
    }

    function choose(index: int): void {
        const item = root.items[index];
        root.expanded = false;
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
            root.choose(root.shown[root.pointed] ?? -1);
        else if (root.expanded && event.key === Qt.Key_Escape)
            root.expanded = false;
        else if (root.expanded && event.key === Qt.Key_Down)
            root.pointed = Math.min(root.shown.length - 1, root.pointed + 1);
        else if (root.expanded && event.key === Qt.Key_Up)
            root.pointed = Math.max(0, root.pointed - 1);
        else
            event.accepted = false;
    }

    onExpandedChanged: {
        search.text = "";
        if (!root.expanded && search.activeFocus)
            keys.forceActiveFocus();
        search.focus = false;
        if (!root.expanded)
            return;
        root.pointed = root.current;
        const below = keys.mapToItem(null, 0, root.pill.height + flyout.height).y;
        const above = keys.mapToItem(null, 0, -flyout.height).y;
        root.upward = Boolean(root.control?.menuOnTop) || (below > root.Window.height * 0.88 && above > 0);
    }

    pillWidth: root.segmented ? root.segmentsWidth : root.headWidth + Math.min(420, Math.max(104, root.span(root.displayText) + 30)) + 60
    note: String(root.control?.subtext ?? "")
    usable: root.control?.enabled ?? true
    over: !root.segmented && area.containsMouse
    down: !root.segmented && area.pressed
    focused: root.held

    onHeldChanged: Qt.callLater(root.closeUnheld)

    FocusScope {
        id: keys

        z: root.expanded ? 50 : 0
        anchors.fill: parent
        activeFocusOnTab: root.usable
        Accessible.role: Accessible.ComboBox
        Accessible.name: `${root.labelText} ${root.displayText}`
        Keys.onPressed: event => root.onKey(event)

        Rectangle {
            id: flyout

            readonly property int rowHeight: 48
            readonly property int head: root.searched ? 58 : 0
            readonly property Item sheet: root.expanded ? Sheet.around(keys) : keys
            readonly property point at: keys.mapToItem(flyout.sheet, 0, 0)

            parent: flyout.sheet
            z: 50
            visible: root.expanded && root.items.length > 0
            onVisibleChanged: {
                if (visible)
                    (root.searched ? search : keys).forceActiveFocus();
            }
            x: flyout.at.x + Math.min(0, root.room - width)
            y: flyout.at.y + (root.upward ? -height - 8 : keys.height + 8)
            width: Math.max(keys.width, 300)
            height: (root.searched ? 7 : root.items.length) * flyout.rowHeight + 12 + flyout.head
            radius: 30
            color: root.s1
            border.width: 1
            border.color: root.s3

            MouseArea {
                anchors.fill: parent
            }

            Rectangle {
                visible: root.searched
                x: 6
                y: 6
                width: parent.width - 12
                height: 52
                radius: 26
                color: root.kit.bg

                TextInput {
                    id: search

                    anchors.fill: parent
                    anchors.leftMargin: 22
                    anchors.rightMargin: 22
                    verticalAlignment: TextInput.AlignVCenter
                    clip: true
                    selectByMouse: true
                    color: root.fg
                    selectionColor: root.accent
                    selectedTextColor: "#ffffff"
                    font.family: root.kit.monoFont
                    font.pixelSize: root.kit.text(14)
                    Accessible.name: hint.text
                    onTextEdited: root.pointed = 0
                    Keys.onPressed: event => {
                        if ([Qt.Key_Return, Qt.Key_Enter, Qt.Key_Escape, Qt.Key_Up, Qt.Key_Down].includes(event.key))
                            root.onKey(event);
                    }

                    Text {
                        id: hint

                        anchors.fill: parent
                        verticalAlignment: Text.AlignVCenter
                        visible: search.text === "" && search.preeditText === ""
                        text: root.kit.tr("Search") ?? "Search"
                        textFormat: Text.PlainText
                        color: root.grey
                        font: search.font
                    }
                }
            }

            GlyphLabel {
                visible: root.shown.length === 0
                x: 28
                y: flyout.head + 6
                height: flyout.rowHeight
                verticalAlignment: Text.AlignVCenter
                text: root.kit.tr("Nothing found") ?? "Nothing found"
                color: root.grey
            }

            ListView {
                anchors.fill: parent
                anchors.margins: 6
                anchors.topMargin: 6 + flyout.head
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                model: root.expanded ? root.shown : []
                currentIndex: root.pointed
                highlightMoveDuration: 0

                delegate: Rectangle {
                    id: option

                    required property int index
                    required property int modelData
                    readonly property bool chosen: option.modelData === root.current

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
                        text: root.textOf(option.modelData)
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
                        onClicked: root.choose(option.modelData)
                    }
                }
            }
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
            Slide {}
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
}
