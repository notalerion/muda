// SPDX-License-Identifier: GPL-3.0-or-later
// From: prototype/profiles/styles/windows/WMenu.qml (end-4/dots-hyprland), its sizes and movement, without Quickshell
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import QtQuick.Templates as T

T.Popup {
    id: root

    // [{ sign, text, checked, run }]
    property var entries: []
    property color ground: "#2C2C2C"
    property color accent: "#4CC2FF"
    property real pace: 1
    property int at: 0
    property real away: 1

    function choose(index: int): void {
        const run = root.entries[index]?.run;
        root.close();
        if (run)
            run();
    }

    x: Math.round(((parent?.width ?? 0) - implicitWidth) / 2)
    y: -implicitHeight
    margins: 10
    implicitWidth: contentItem.implicitWidth
    implicitHeight: contentItem.implicitHeight
    focus: true
    closePolicy: T.Popup.CloseOnEscape | T.Popup.CloseOnPressOutsideParent
    onAboutToShow: root.at = Math.max(0, root.entries.findIndex(e => e.checked))

    enter: Transition {
        NumberAnimation {
            property: "away"
            from: 1
            to: 0
            duration: Math.round(250 * root.pace)
            easing.type: Easing.BezierSpline
            easing.bezierCurve: [0, 0, 0, 1, 1, 1]
        }
    }
    exit: Transition {
        NumberAnimation {
            property: "away"
            from: 0
            to: 1
            duration: Math.round(120 * root.pace)
            easing.type: Easing.BezierSpline
            easing.bezierCurve: [0.2, 0.4, 0.6, 1, 1, 1]
        }
    }

    contentItem: FocusScope {
        focus: true
        implicitWidth: pane.implicitWidth + 20
        implicitHeight: pane.implicitHeight + 20
        clip: true

        Keys.onPressed: event => {
            const count = root.entries.length;
            if (event.key === Qt.Key_Down)
                root.at = (root.at + 1) % count;
            else if (event.key === Qt.Key_Up)
                root.at = (root.at + count - 1) % count;
            else if (event.key === Qt.Key_Home)
                root.at = 0;
            else if (event.key === Qt.Key_End)
                root.at = count - 1;
            else if ([Qt.Key_Return, Qt.Key_Enter, Qt.Key_Space].includes(event.key) && !event.isAutoRepeat)
                root.choose(root.at);
            else if (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab)
                root.close();
            else
                return;
            event.accepted = true;
        }

        RectangularShadow {
            anchors.fill: pane
            radius: pane.radius
            blur: 10
            spread: 2
            offset: Qt.vector2d(0, 4)
            color: "#61161616"
        }

        Rectangle {
            id: pane

            x: 10
            y: 10 + root.away * parent.height
            width: parent.width - 20
            height: parent.height - 20
            implicitWidth: Math.max(120, rows.implicitWidth) + 2
            implicitHeight: rows.implicitHeight + 6
            radius: 8
            color: root.ground
            border.width: 1
            border.color: "#404040"

            ColumnLayout {
                id: rows

                anchors {
                    fill: parent
                    leftMargin: 1
                    rightMargin: 1
                    topMargin: 3
                    bottomMargin: 3
                }
                spacing: 0

                Repeater {
                    model: root.entries

                    Item {
                        id: row

                        required property var modelData
                        required property int index

                        Layout.fillWidth: true
                        implicitWidth: line.implicitWidth + 30
                        implicitHeight: 32
                        Accessible.role: Accessible.MenuItem
                        Accessible.name: row.modelData.text

                        Rectangle {
                            anchors {
                                fill: parent
                                leftMargin: 4
                                rightMargin: 4
                                topMargin: 2
                                bottomMargin: 2
                            }
                            radius: 4
                            color: press.pressed ? "#0AFFFFFF" : root.at === row.index || row.modelData.checked ? "#0FFFFFFF" : "transparent"
                            border.width: root.at === row.index ? 1 : 0
                            border.color: "#33FFFFFF"

                            Rectangle {
                                visible: Boolean(row.modelData.checked)
                                anchors.verticalCenter: parent.verticalCenter
                                width: 3
                                height: 16
                                radius: 1.5
                                color: root.accent
                            }
                        }
                        Row {
                            id: line

                            x: 15
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 12

                            Icon {
                                visible: Boolean(row.modelData.sign)
                                anchors.verticalCenter: parent.verticalCenter
                                sign: row.modelData.sign ?? ""
                                size: 16
                                ink: "#FFFFFF"
                            }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: row.modelData.text
                                textFormat: Text.PlainText
                                renderType: Text.NativeRendering
                                color: "#FFFFFF"
                                font.family: root.font.family
                                font.pixelSize: root.font.pixelSize
                            }
                        }
                        MouseArea {
                            id: press

                            anchors.fill: parent
                            hoverEnabled: true
                            onEntered: root.at = row.index
                            onClicked: root.choose(row.index)
                        }
                    }
                }
            }
        }
    }
}
