// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "pages"

Rectangle {
    id: root

    property var control: null
    property var kit: null
    property var tokens: ({})
    property bool drawCard: false

    readonly property color cardBg: root.kit?.cardColor ?? "#0e0e0e"
    readonly property color cardBorder: root.kit?.cardBorderColor ?? "#262626"
    readonly property color fgColor: root.kit?.fg ?? "#f2f2f2"
    readonly property color subfgColor: root.kit?.subfg ?? "#8c8c8c"
    readonly property color accentColor: root.kit?.accent ?? "#d71921"
    readonly property color trackBg: root.kit?.trackBg ?? "#262626"
    readonly property color trackFill: root.kit?.trackFill ?? "#f2f2f2"
    readonly property color thumbOuter: root.kit?.thumbOuter ?? "#f2f2f2"
    readonly property color thumbInner: root.kit?.thumbInner ?? "#000000"
    readonly property string fontFamily: root.kit?.fontFamily ?? "Space Grotesk"
    readonly property string monoFont: root.kit?.monoFont ?? "Space Mono"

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
    radius: root.drawCard ? (root.kit?.cardRadius ?? 16) : 0
    border.width: root.drawCard ? (root.kit?.cardBorderWidth ?? 1) : 0
    border.color: root.drawCard ? root.cardBorder : "transparent"

    implicitWidth: 360
    implicitHeight: Math.max(70, row.implicitHeight + 28)

    RowLayout {
        id: row

        anchors.fill: parent
        anchors.leftMargin: 18
        anchors.rightMargin: 18
        anchors.topMargin: 12
        anchors.bottomMargin: 12
        spacing: 14
        opacity: root.rowEnabled ? 1.0 : 0.42

        SettingsIcon {
            name: root.iconKey
            size: 18
            color: root.fgColor
            accentColor: root.accentColor
            Layout.alignment: Qt.AlignVCenter
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 8

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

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
                    text: root.valueText
                    textFormat: Text.PlainText
                    color: root.subfgColor
                    font {
                        family: root.monoFont
                        pixelSize: 12
                        letterSpacing: 0.6
                    }
                }
            }

            // Nothing LED-dot segmented rail + monochrome circular thumb
            Item {
                id: sliderTrackArea

                Layout.fillWidth: true
                implicitHeight: 22

                Row {
                    id: dotRow

                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 4

                    readonly property int dotCount: Math.max(12, Math.floor((width + 4) / 8))

                    Repeater {
                        model: dotRow.dotCount

                        Rectangle {
                            required property int index
                            readonly property real frac: (index + 0.5) / Math.max(1, dotRow.dotCount)
                            readonly property bool lit: frac <= root.value

                            width: 4
                            height: 4
                            radius: 2
                            color: lit ? root.trackFill : root.trackBg
                        }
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
                    border.color: root.cardBorder

                    Rectangle {
                        anchors.centerIn: parent
                        width: sliderMouse.pressed ? 8 : (sliderMouse.containsMouse ? 6 : 4)
                        height: width
                        radius: width / 2
                        color: root.thumbInner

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
                    cursorShape: Qt.PointingHandCursor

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
}
