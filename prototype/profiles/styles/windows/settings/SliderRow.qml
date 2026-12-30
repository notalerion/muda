// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Layouts
import "pages"

Rectangle {
    id: root

    property var control: null
    property var kit: null
    property var tokens: ({})
    property bool drawCard: false

    readonly property color cardBg: root.kit?.cardColor ?? "#2b2b2b"
    readonly property color cardBorder: root.kit?.cardBorderColor ?? "#353535"
    readonly property color fgColor: root.kit?.fg ?? "#ffffff"
    readonly property color subfgColor: root.kit?.subfg ?? "#c8c8c8"
    readonly property color accentColor: root.kit?.accent ?? "#4cc2ff"
    readonly property color trackBg: root.kit?.trackBg ?? "#545454"
    readonly property color thumbOuter: root.kit?.thumbOuter ?? "#454545"
    readonly property color thumbBorder: root.kit?.thumbBorder ?? "#5e5e5e"
    readonly property string fontFamily: root.kit?.fontFamily ?? "Noto Sans"

    readonly property real value: Math.max(0, Math.min(1, Number(root.control?.value ?? 0)))
    readonly property bool rowEnabled: root.control ? Boolean(root.control.enabled) : true
    readonly property string labelText: String(root.control?.label ?? "")
    readonly property string valueText: String(root.control?.valueLabel ?? "")
    readonly property string iconKey: {
        const raw = String(root.control?.icon ?? "volume_up");
        if (root.kit && typeof root.kit.icon === "function")
            return String(root.kit.icon(raw));
        return raw;
    }

    function emitMoved(nextVal: real): void {
        const clamped = Math.max(0, Math.min(1, nextVal));
        if (root.control && typeof root.control.moved === "function")
            root.control.moved(clamped);
    }

    color: root.drawCard ? root.cardBg : "transparent"
    radius: root.drawCard ? (root.kit?.cardRadius ?? 4) : 0
    border.width: root.drawCard ? (root.kit?.cardBorderWidth ?? 1) : 0
    border.color: root.drawCard ? root.cardBorder : "transparent"

    implicitWidth: 360
    implicitHeight: Math.max(68, row.implicitHeight + 24)

    RowLayout {
        id: row

        anchors.fill: parent
        anchors.leftMargin: 16
        anchors.rightMargin: 16
        anchors.topMargin: 12
        anchors.bottomMargin: 12
        spacing: 20
        opacity: root.rowEnabled ? 1.0 : 0.45

        SettingsIcon {
            name: root.iconKey
            size: 20
            Layout.leftMargin: 2
            color: root.fgColor
            Layout.alignment: Qt.AlignVCenter
        }

        Text {
            Layout.fillWidth: true
            text: root.labelText
            color: root.fgColor
            font.family: root.fontFamily
            font.pixelSize: 14
            elide: Text.ElideRight
        }

        Text {
            Layout.rightMargin: -8
            text: root.valueText
            color: root.fgColor
            font.family: root.fontFamily
            font.pixelSize: 14
        }

        // Fluent horizontal slider
        Item {
            id: sliderTrackArea

            Layout.preferredWidth: Math.min(240, Math.round(root.width * 0.4))
            implicitHeight: 32

            Rectangle {
                id: track

                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                height: 4
                radius: 2
                color: root.trackBg

                Rectangle {
                    anchors.left: parent.left
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    width: Math.round(parent.width * root.value)
                    radius: 2
                    color: root.accentColor
                }
            }

            Rectangle {
                id: thumb

                width: 18
                height: 18
                radius: 9
                anchors.verticalCenter: parent.verticalCenter
                x: Math.round((sliderTrackArea.width - width) * root.value)
                color: root.thumbOuter
                border.width: 1
                border.color: root.thumbBorder

                Rectangle {
                    anchors.centerIn: parent
                    width: sliderMouse.pressed ? 8 : (sliderMouse.containsMouse ? 12 : 10)
                    height: width
                    radius: width / 2
                    color: root.accentColor

                    Behavior on width {
                        NumberAnimation {
                            duration: 90
                        }
                    }
                }
            }

            Tap {
                id: sliderMouse

                anchors.fill: parent
                enabled: root.rowEnabled

                function updateFromX(mx: real): void {
                    const usable = Math.max(1, sliderTrackArea.width - thumb.width);
                    const ratio = (mx - thumb.width / 2) / usable;
                    root.emitMoved(ratio);
                }

                presses: false
                Keys.onLeftPressed: root.emitMoved(root.value - 0.05)
                Keys.onRightPressed: root.emitMoved(root.value + 0.05)

                onPressed: mouse => updateFromX(mouse.x)
                onPositionChanged: mouse => {
                    if (pressed)
                        updateFromX(mouse.x);
                }
                onWheel: wheel => {
                    const delta = wheel.angleDelta.y;
                    if (delta > 0)
                        root.emitMoved(root.value + 0.05);
                    else if (delta < 0)
                        root.emitMoved(root.value - 0.05);
                }
            }
        }
    }
}
