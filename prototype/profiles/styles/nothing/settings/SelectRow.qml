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

    readonly property color fgColor: root.kit?.fg ?? "#f2f2f2"
    readonly property color subfgColor: root.kit?.subfg ?? "#8c8c8c"
    readonly property color inputBg: root.kit?.inputBg ?? "#0a0a0a"
    readonly property color inputBorder: root.kit?.inputBorder ?? "#2a2a2a"
    readonly property color inputFocus: root.kit?.inputFocusBorder ?? "#f2f2f2"
    readonly property color cardBg: root.kit?.cardColor ?? "#0e0e0e"
    readonly property color cardHover: root.kit?.cardHover ?? "#1a1a1a"
    readonly property color navActive: root.kit?.navActive ?? "#1a1a1a"
    readonly property color accentColor: root.kit?.accent ?? "#d71921"
    readonly property string fontFamily: root.kit?.fontFamily ?? "Space Grotesk"

    readonly property string labelText: String(root.control?.label ?? "")
    readonly property string subText: String(root.control?.subtext ?? "")
    readonly property var items: root.control?.menuItems ?? []
    readonly property var activeItem: root.control?.active ?? null
    readonly property string displayText: {
        if (root.activeItem && root.activeItem.text !== undefined)
            return String(root.activeItem.text);
        return String(root.control?.fallbackText ?? "");
    }
    property int pointed: -1 // by the keyboard

    function choose(item: var): void {
        root.expanded = false;
        if (item !== undefined && typeof root.control?.selected === "function")
            root.control.selected(item);
    }

    onExpandedChanged: {
        if (!root.expanded)
            return;
        root.pointed = root.items.indexOf(root.activeItem);
        comboBtn.forceActiveFocus();
    }

    readonly property bool openAbove: Boolean(root.control?.menuOnTop ?? false)

    implicitWidth: 360
    implicitHeight: Math.max(58, contentRow.implicitHeight + 24)

    RowLayout {
        id: contentRow

        anchors.fill: parent
        anchors.leftMargin: 18
        anchors.rightMargin: 18
        anchors.topMargin: 12
        anchors.bottomMargin: 12
        spacing: 14

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 2

            Text {
                Layout.fillWidth: true
                text: root.labelText
                textFormat: Text.PlainText
                color: root.fgColor
                font.family: root.fontFamily
                font.pixelSize: 14
                font.weight: Font.Medium
                elide: Text.ElideRight
            }

            Text {
                Layout.fillWidth: true
                visible: root.subText !== ""
                text: root.subText
                textFormat: Text.PlainText
                color: root.subfgColor
                font.family: root.fontFamily
                font.pixelSize: 12
                elide: Text.ElideRight
            }
        }

        // Rounded Nothing dropdown pill button
        Rectangle {
            id: comboBtn

            implicitWidth: Math.max(136, Math.min(240, comboRow.implicitWidth + 28))
            implicitHeight: 34
            radius: 17
            color: comboMouse.containsMouse ? root.cardHover : root.inputBg
            border.width: 1
            border.color: root.expanded || activeFocus ? root.inputFocus : root.inputBorder
            Layout.alignment: Qt.AlignVCenter
            activeFocusOnTab: true
            Accessible.role: Accessible.ComboBox
            Accessible.name: `${root.labelText} ${root.displayText}`
            onActiveFocusChanged: {
                if (!activeFocus)
                    root.expanded = false;
            }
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
                anchors.leftMargin: 14
                anchors.rightMargin: 12
                spacing: 8

                Text {
                    Layout.fillWidth: true
                    text: root.displayText
                    textFormat: Text.PlainText
                    color: root.fgColor
                    font.family: root.fontFamily
                    font.pixelSize: 13
                    elide: Text.ElideRight
                }

                SettingsIcon {
                    name: "chevron_down"
                    size: 14
                    color: root.subfgColor
                    accentColor: root.accentColor
                }
            }

            MouseArea {
                id: comboMouse

                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.expanded = !root.expanded
            }

            // Bordered monochrome flyout menu
            Rectangle {
                id: flyout

                visible: root.expanded && root.items.length > 0
                z: 50
                width: Math.max(comboBtn.width, 184)
                height: Math.min(240, menuCol.implicitHeight + 12)
                anchors.right: parent.right
                y: root.openAbove ? -(height + 6) : (comboBtn.height + 6)
                radius: 12
                color: root.cardBg
                border.width: 1
                border.color: root.inputBorder
                clip: true

                Flickable {
                    anchors.fill: parent
                    anchors.margins: 6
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
                                readonly property bool pointed: opt.index === root.pointed
                                readonly property bool selected: opt.modelData === root.activeItem

                                Layout.fillWidth: true
                                implicitHeight: 34
                                radius: 8
                                color: opt.selected
                                    ? root.navActive
                                    : (optArea.containsMouse ? root.cardHover : "transparent")
                                border.width: opt.pointed ? 1 : 0
                                border.color: root.inputFocus

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 12
                                    anchors.rightMargin: 12
                                    spacing: 8

                                    Text {
                                        Layout.fillWidth: true
                                        text: String(opt.modelData?.text ?? "")
                                        textFormat: Text.PlainText
                                        color: opt.selected ? root.fgColor : root.subfgColor
                                        font.family: root.fontFamily
                                        font.pixelSize: 13
                                        font.weight: opt.selected ? Font.Medium : Font.Normal
                                        elide: Text.ElideRight
                                    }

                                    Rectangle {
                                        visible: opt.selected
                                        implicitWidth: 6
                                        implicitHeight: 6
                                        radius: 3
                                        color: root.accentColor
                                        Layout.alignment: Qt.AlignVCenter
                                    }
                                }

                                MouseArea {
                                    id: optArea

                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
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
