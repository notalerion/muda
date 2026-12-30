// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts

Item {
    id: root

    property var control: null
    property var kit: null
    property var tokens: ({})
    property bool expanded: false

    readonly property color fgColor: root.kit?.fg ?? "#ffffff"
    readonly property color subfgColor: root.kit?.subfg ?? "#c8c8c8"
    readonly property color inputBg: root.kit?.inputBg ?? "#2a2a2a"
    readonly property color inputBorder: root.kit?.inputBorder ?? "#3d3d3d"
    readonly property color cardBg: root.kit?.cardColor ?? "#2b2b2b"
    readonly property color cardHover: root.kit?.cardHover ?? "#323232"
    readonly property color navActive: root.kit?.navActive ?? "#2d2d2d"
    readonly property color accentColor: root.kit?.accent ?? "#4cc2ff"
    readonly property string fontFamily: root.kit?.fontFamily ?? "Noto Sans"

    readonly property string labelText: String(root.control?.label ?? "")
    readonly property string subText: String(root.control?.subtext ?? "")
    readonly property var items: root.control?.menuItems ?? []
    readonly property var activeItem: root.control?.active ?? null
    readonly property string displayText: {
        if (root.activeItem && root.activeItem.text !== undefined)
            return String(root.activeItem.text);
        return String(root.control?.fallbackText ?? "");
    }
    property bool openAbove: false
    property int pointed: -1 // by the keyboard

    function choose(item: var): void {
        root.expanded = false;
        if (item !== undefined && typeof root.control?.selected === "function")
            root.control.selected(item);
    }

    // Up when there is no room below
    onExpandedChanged: {
        if (!root.expanded)
            return;
        const at = comboBtn.mapToItem(null, 0, 0).y;
        const room = (comboBtn.Window.window?.height ?? 100000) - at - comboBtn.height - 12;
        root.openAbove = Boolean(root.control?.menuOnTop) || flyout.height > room && at > flyout.height + 60;
        root.pointed = root.items.indexOf(root.activeItem);
        comboBtn.forceActiveFocus();
    }

    implicitWidth: 360
    implicitHeight: Math.max(68, contentRow.implicitHeight + 24)

    RowLayout {
        id: contentRow

        anchors.fill: parent
        anchors.leftMargin: 16
        anchors.rightMargin: 16
        anchors.topMargin: 12
        anchors.bottomMargin: 12
        spacing: 20

        SettingsIcon {
            visible: name !== ""
            name: String(root.kit?.icon(root.control?.icon ?? "") ?? "")
            size: 20
            Layout.leftMargin: 2
            color: root.fgColor
            Layout.alignment: Qt.AlignVCenter
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 2

            Text {
                Layout.fillWidth: true
                text: root.labelText
                color: root.fgColor
                font.family: root.fontFamily
                font.pixelSize: 14
                elide: Text.ElideRight
            }

            Text {
                Layout.fillWidth: true
                visible: root.subText !== ""
                text: root.subText
                color: root.subfgColor
                font.family: root.fontFamily
                font.pixelSize: 12
                elide: Text.ElideRight
            }
        }

        // Fluent 2 ComboBox button
        Rectangle {
            id: comboBtn

            implicitWidth: Math.max(132, Math.min(240, comboRow.implicitWidth + 24))
            implicitHeight: 32
            radius: 4
            color: comboMouse.containsMouse ? root.cardHover : root.inputBg
            border.width: 1
            border.color: root.expanded || activeFocus ? root.accentColor : root.inputBorder
            Layout.alignment: Qt.AlignVCenter
            activeFocusOnTab: true
            Accessible.role: Accessible.ComboBox
            Accessible.name: `${root.labelText} ${root.displayText}`
            onActiveFocusChanged: if (!activeFocus)
                root.expanded = false
            Keys.onPressed: event => {
                const enter = [Qt.Key_Return, Qt.Key_Enter, Qt.Key_Space].includes(event.key);
                if (enter && !root.expanded)
                    root.expanded = true;
                else if (enter)
                    root.choose(root.items[root.pointed]);
                else if (root.expanded && event.key === Qt.Key_Escape)
                    root.expanded = false;
                else if (root.expanded && event.key === Qt.Key_Down)
                    root.pointed = Math.min(root.items.length - 1, root.pointed + 1);
                else if (root.expanded && event.key === Qt.Key_Up)
                    root.pointed = Math.max(0, root.pointed - 1);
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
                    font.pixelSize: 14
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

                visible: root.expanded && root.items.length > 0
                z: 50
                width: Math.max(comboBtn.width, 180)
                height: Math.min(240, menuCol.implicitHeight + 8)
                anchors.right: parent.right
                y: root.openAbove ? -(height + 4) : (comboBtn.height + 4)
                radius: 6
                color: root.kit?.flyoutBg ?? "#2c2c2c"
                border.width: 1
                border.color: root.inputBorder
                clip: true

                Flickable {
                    anchors.fill: parent
                    anchors.margins: 4
                    contentWidth: width
                    contentHeight: menuCol.implicitHeight
                    clip: true

                    ColumnLayout {
                        id: menuCol

                        width: parent.width
                        spacing: 2

                        Repeater {
                            model: root.items

                            delegate: Rectangle {
                                id: opt

                                required property var modelData
                                required property int index
                                readonly property bool selected: opt.modelData === root.activeItem

                                Layout.fillWidth: true
                                implicitHeight: 34
                                radius: 4
                                color: opt.selected
                                    ? root.navActive
                                    : (optArea.containsMouse || opt.index === root.pointed ? root.cardHover : "transparent")

                                Rectangle {
                                    visible: opt.selected
                                    anchors.left: parent.left
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 3
                                    height: 16
                                    radius: 2
                                    color: root.accentColor
                                }

                                Text {
                                    anchors.fill: parent
                                    anchors.leftMargin: 12
                                    anchors.rightMargin: 10
                                    verticalAlignment: Text.AlignVCenter
                                    text: String(opt.modelData?.text ?? "")
                                    color: root.fgColor
                                    font.family: root.fontFamily
                                    font.pixelSize: 14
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
            }
        }
    }
}
