// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.pieces
import ".." as Style

FluentRow {
    id: root

    property bool expanded: false

    readonly property var items: root.control?.menuItems ?? []
    readonly property var activeItem: root.control?.active ?? null
    readonly property string displayText: {
        if (root.activeItem && root.activeItem.text !== undefined)
            return String(root.activeItem.text);
        return String(root.control?.fallbackText ?? "");
    }
    property bool openAbove: false
    property int pointed: -1 // by the keyboard
    property string typed: ""
    readonly property bool searches: root.items.length > 8
    readonly property var found: root.typed === "" ? Array.from(root.items) : Find.find(Array.from(root.items), root.typed, c => String(c?.text ?? ""))

    function choose(item: var): void {
        root.expanded = false;
        if (item !== undefined && typeof root.control?.selected === "function")
            root.control.selected(item);
    }

    function search(words: string): void {
        root.typed = words;
        root.pointed = words === "" ? root.found.indexOf(root.activeItem) : 0;
    }

    // Up when there is no room below
    onExpandedChanged: {
        if (!root.expanded)
            return;
        const at = comboBtn.mapToItem(null, 0, 0).y;
        const room = (comboBtn.Window.window?.height ?? 100000) - at - comboBtn.height - 12;
        root.openAbove = Boolean(root.control?.menuOnTop) || flyout.height > room && at > flyout.height + 60;
        root.search("");
        list.positionViewAtIndex(Math.max(0, root.pointed), ListView.Center);
        comboBtn.forceActiveFocus();
    }

    off: !(root.control?.enabled ?? true)
    place: [
        // Fluent 2 ComboBox button
        Rectangle {
            id: comboBtn

            implicitWidth: Math.max(132, Math.min(240, comboRow.implicitWidth + 24))
            implicitHeight: 32
            radius: 4
            color: comboMouse.containsMouse ? root.kit.cardHover : root.kit.inputBg
            border.width: 1
            border.color: root.expanded || activeFocus ? root.kit.accent : root.kit.inputBorder
            Layout.alignment: Qt.AlignVCenter
            activeFocusOnTab: true
            Accessible.role: Accessible.ComboBox
            Accessible.name: `${root.heading} ${root.displayText}`
            onActiveFocusChanged: if (!activeFocus)
                root.expanded = false
            Keys.onPressed: event => {
                const enter = [Qt.Key_Return, Qt.Key_Enter].includes(event.key) || event.key === Qt.Key_Space && root.typed === "";
                const letter = root.expanded && root.searches && event.text >= " " && event.text !== "\x7f" && !(event.modifiers & (Qt.ControlModifier | Qt.AltModifier));
                if (enter && !root.expanded)
                    root.expanded = true;
                else if (enter)
                    root.choose(root.found[root.pointed]);
                else if (root.expanded && event.key === Qt.Key_Escape)
                    root.expanded = false;
                else if (root.expanded && event.key === Qt.Key_Down)
                    root.pointed = Math.min(root.found.length - 1, root.pointed + 1);
                else if (root.expanded && event.key === Qt.Key_Up)
                    root.pointed = Math.max(0, root.pointed - 1);
                else if (root.expanded && event.key === Qt.Key_Backspace)
                    root.search(root.typed.slice(0, -1));
                else if (letter)
                    root.search(root.typed + event.text);
                else
                    return;
                event.accepted = true;
            }

            RowLayout {
                id: comboRow

                anchors.fill: parent
                anchors.leftMargin: 12
                anchors.rightMargin: 10
                spacing: 8

                Text {
                    Layout.fillWidth: true
                    text: root.displayText
                    color: root.fgColor
                    font.family: root.fontFamily
                    font.pixelSize: Style.Looks.text(14)
                    elide: Text.ElideRight
                }

                SettingsIcon {
                    name: "chevron_down"
                    size: 12
                    color: root.subfgColor
                }
            }

            MouseArea {
                id: comboMouse

                anchors.fill: parent
                hoverEnabled: true
                onClicked: root.expanded = !root.expanded
            }

            // Fluent flyout menu
            Rectangle {
                id: flyout

                readonly property Item sheet: root.expanded ? Sheet.around(comboBtn) : comboBtn
                readonly property point at: comboBtn.mapToItem(flyout.sheet, 0, 0)

                parent: flyout.sheet
                visible: root.expanded && root.items.length > 0
                z: 50
                width: Math.max(comboBtn.width, 180)
                height: Math.min(240, root.items.length * 36 + 6) + list.y - 4
                x: flyout.at.x + comboBtn.width - width
                y: flyout.at.y + (root.openAbove ? -(height + 4) : comboBtn.height + 4)
                radius: 6
                color: root.kit.flyoutBg
                border.width: 1
                border.color: root.kit.windowBorder
                clip: true

                Text {
                    x: 16
                    y: 4
                    width: parent.width - 32
                    height: 32
                    visible: root.searches
                    verticalAlignment: Text.AlignVCenter
                    text: root.typed || root.kit.tr("Type to search")
                    textFormat: Text.PlainText
                    color: root.typed === "" ? root.subfgColor : root.fgColor
                    font.family: root.fontFamily
                    font.pixelSize: Style.Looks.text(14)
                    elide: Text.ElideLeft
                }

                ListView {
                    id: list

                    x: 4
                    y: root.searches ? 40 : 4
                    width: parent.width - 8
                    height: parent.height - y - 4
                    clip: true
                    spacing: 2
                    boundsBehavior: Flickable.StopAtBounds
                    model: root.expanded ? root.found : []
                    currentIndex: root.pointed
                    highlightFollowsCurrentItem: true
                    highlightMoveDuration: 0

                    delegate: Rectangle {
                        id: opt

                        required property var modelData
                        required property int index
                        readonly property bool selected: opt.modelData === root.activeItem

                        width: list.width
                        height: 34
                        radius: 4
                        color: opt.selected
                            ? root.kit.navActive
                            : (optArea.containsMouse || opt.index === root.pointed ? root.kit.cardHover : "transparent")

                        Rectangle {
                            visible: opt.selected
                            anchors.left: parent.left
                            anchors.verticalCenter: parent.verticalCenter
                            width: 3
                            height: 16
                            radius: 2
                            color: root.kit.accent
                        }

                        Text {
                            anchors.fill: parent
                            anchors.leftMargin: 12
                            anchors.rightMargin: 10
                            verticalAlignment: Text.AlignVCenter
                            text: String(opt.modelData?.text ?? "")
                            color: root.fgColor
                            font.family: root.fontFamily
                            font.pixelSize: Style.Looks.text(14)
                            elide: Text.ElideRight
                        }

                        MouseArea {
                            id: optArea

                            anchors.fill: parent
                            hoverEnabled: true
                            onClicked: root.choose(opt.modelData)
                        }
                    }
                }
            }
        }
    ]
}
