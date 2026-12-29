// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Layouts

Item {
    id: root

    property var control: null
    property var kit: null
    property var tokens: ({})

    readonly property color fgColor: root.kit?.fg ?? "#f2f2f2"
    readonly property color subfgColor: root.kit?.subfg ?? "#8c8c8c"
    readonly property color inputBg: root.kit?.inputBg ?? "#0a0a0a"
    readonly property color inputBorder: root.kit?.inputBorder ?? "#2a2a2a"
    readonly property color cardHover: root.kit?.cardHover ?? "#1a1a1a"
    readonly property color cardPressed: root.kit?.cardPressed ?? "#222222"
    readonly property color accentColor: root.kit?.accent ?? "#d71921"
    readonly property string fontFamily: root.kit?.fontFamily ?? "Space Grotesk"
    readonly property string monoFont: root.kit?.monoFont ?? "Space Mono"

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

        // Rounded Nothing monochrome stepper pill
        Rectangle {
            implicitWidth: 120
            implicitHeight: 34
            radius: 17
            color: root.inputBg
            border.width: 1
            border.color: root.inputBorder
            Layout.alignment: Qt.AlignVCenter

            RowLayout {
                anchors.fill: parent
                anchors.margins: 2
                spacing: 0

                Rectangle {
                    implicitWidth: 30
                    Layout.fillHeight: true
                    radius: 15
                    color: decArea.pressed ? root.cardPressed : (decArea.containsMouse ? root.cardHover : "transparent")
                    opacity: root.currentVal > root.minVal ? 1.0 : 0.35

                    SettingsIcon {
                        anchors.centerIn: parent
                        name: "minus"
                        size: 14
                        color: root.fgColor
                        accentColor: root.accentColor
                    }

                    MouseArea {
                        id: decArea

                        anchors.fill: parent
                        enabled: root.currentVal > root.minVal
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.stepBy(-1)
                    }
                }

                Text {
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    text: Number.isInteger(root.currentVal) ? String(root.currentVal) : root.currentVal.toFixed(1)
                    textFormat: Text.PlainText
                    color: root.fgColor
                    font {
                        family: root.monoFont
                        pixelSize: 13
                    }
                }

                Rectangle {
                    implicitWidth: 30
                    Layout.fillHeight: true
                    radius: 15
                    color: incArea.pressed ? root.cardPressed : (incArea.containsMouse ? root.cardHover : "transparent")
                    opacity: root.currentVal < root.maxVal ? 1.0 : 0.35

                    SettingsIcon {
                        anchors.centerIn: parent
                        name: "plus"
                        size: 14
                        color: root.fgColor
                        accentColor: root.accentColor
                    }

                    MouseArea {
                        id: incArea

                        anchors.fill: parent
                        enabled: root.currentVal < root.maxVal
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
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
