// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import qs.pieces
import QtQuick.Layouts
import "pages"
import ".." as Style

FluentRow {
    id: root

    readonly property real minVal: Number(root.control?.from ?? 0)
    readonly property real maxVal: Number(root.control?.to ?? 99)
    readonly property real stepVal: Math.max(0.0001, Number(root.control?.stepSize ?? 1))
    readonly property real currentVal: Number(root.control?.value ?? 0)

    function stepBy(dir: int): void {
        const next = Math.max(root.minVal, Math.min(root.maxVal, Math.round((root.currentVal + dir * root.stepVal) * 10000) / 10000));
        if (root.control && typeof root.control.moved === "function")
            root.control.moved(next);
    }

    place: [
        // Fluent 2 NumberBox
        Rectangle {
            implicitWidth: 118
            implicitHeight: 32
            radius: 4
            color: root.kit.inputBg
            border.width: 1
            border.color: root.kit.inputBorder
            Layout.alignment: Qt.AlignVCenter

            Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.leftMargin: 1
                anchors.rightMargin: 1
                height: 1
                color: root.kit.inputBottomBorder
            }

            RowLayout {
                anchors.fill: parent
                spacing: 0

                Rectangle {
                    implicitWidth: 32
                    Layout.fillHeight: true
                    radius: 3
                    color: decArea.pressed ? root.kit.cardPressed : (decArea.containsMouse ? root.kit.cardHover : "transparent")
                    opacity: root.currentVal > root.minVal ? 1.0 : 0.4

                    SettingsIcon {
                        anchors.centerIn: parent
                        name: "minus"
                        size: 12
                        color: root.fgColor
                    }

                    TapArea {
                        id: decArea

                        anchors.fill: parent
                        enabled: root.currentVal > root.minVal
                        onClicked: root.stepBy(-1)
                    }
                }

                Text {
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    text: Number.isInteger(root.currentVal) ? String(root.currentVal) : root.currentVal.toFixed(1)
                    color: root.fgColor
                    font.family: root.fontFamily
                    font.pixelSize: Style.Looks.text(14)
                }

                Rectangle {
                    implicitWidth: 32
                    Layout.fillHeight: true
                    radius: 3
                    color: incArea.pressed ? root.kit.cardPressed : (incArea.containsMouse ? root.kit.cardHover : "transparent")
                    opacity: root.currentVal < root.maxVal ? 1.0 : 0.4

                    SettingsIcon {
                        anchors.centerIn: parent
                        name: "plus"
                        size: 12
                        color: root.fgColor
                    }

                    TapArea {
                        id: incArea

                        anchors.fill: parent
                        enabled: root.currentVal < root.maxVal
                        onClicked: root.stepBy(1)
                    }
                }
            }
        }
    ]
}
