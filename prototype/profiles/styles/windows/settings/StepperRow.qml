// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Layouts

Item {
    id: root

    property var control: null
    property var kit: null
    property var tokens: ({})

    readonly property color fgColor: root.kit?.fg ?? "#ffffff"
    readonly property color subfgColor: root.kit?.subfg ?? "#c8c8c8"
    readonly property color inputBg: root.kit?.inputBg ?? "#2a2a2a"
    readonly property color inputBorder: root.kit?.inputBorder ?? "#3d3d3d"
    readonly property color inputBottom: root.kit?.inputBottomBorder ?? "#9a9a9a"
    readonly property color cardHover: root.kit?.cardHover ?? "#323232"
    readonly property color cardPressed: root.kit?.cardPressed ?? "#262626"
    readonly property string fontFamily: root.kit?.fontFamily ?? "Noto Sans"

    readonly property string labelText: String(root.control?.label ?? "")
    readonly property string subText: String(root.control?.subtext ?? "")
    readonly property real minVal: Number(root.control?.from ?? 0)
    readonly property real maxVal: Number(root.control?.to ?? 99)
    readonly property real stepVal: Math.max(0.0001, Number(root.control?.stepSize ?? 1))
    readonly property real currentVal: Number(root.control?.value ?? 0)

    function stepBy(dir: int): void {
        const next = Math.max(root.minVal, Math.min(root.maxVal, Math.round((root.currentVal + dir * root.stepVal) * 10000) / 10000));
        if (root.control && typeof root.control.moved === "function")
            root.control.moved(next);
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

        // Fluent 2 NumberBox
        Rectangle {
            implicitWidth: 118
            implicitHeight: 32
            radius: 4
            color: root.inputBg
            border.width: 1
            border.color: root.inputBorder
            Layout.alignment: Qt.AlignVCenter

            Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.leftMargin: 1
                anchors.rightMargin: 1
                height: 1
                color: root.inputBottom
            }

            RowLayout {
                anchors.fill: parent
                spacing: 0

                Rectangle {
                    implicitWidth: 32
                    Layout.fillHeight: true
                    radius: 3
                    color: decArea.pressed ? root.cardPressed : (decArea.containsMouse ? root.cardHover : "transparent")
                    opacity: root.currentVal > root.minVal ? 1.0 : 0.4

                    SettingsIcon {
                        anchors.centerIn: parent
                        name: "minus"
                        size: 12
                        color: root.fgColor
                    }

                    MouseArea {
                        id: decArea

                        anchors.fill: parent
                        enabled: root.currentVal > root.minVal
                        hoverEnabled: true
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
                    font.pixelSize: 14
                }

                Rectangle {
                    implicitWidth: 32
                    Layout.fillHeight: true
                    radius: 3
                    color: incArea.pressed ? root.cardPressed : (incArea.containsMouse ? root.cardHover : "transparent")
                    opacity: root.currentVal < root.maxVal ? 1.0 : 0.4

                    SettingsIcon {
                        anchors.centerIn: parent
                        name: "plus"
                        size: 12
                        color: root.fgColor
                    }

                    MouseArea {
                        id: incArea

                        anchors.fill: parent
                        enabled: root.currentVal < root.maxVal
                        hoverEnabled: true
                        onClicked: root.stepBy(1)
                    }
                }
            }

            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.NoButton
                onWheel: wheel => {
                    if (wheel.angleDelta.y > 0)
                        root.stepBy(1);
                    else if (wheel.angleDelta.y < 0)
                        root.stepBy(-1);
                }
            }
        }
    }
}
