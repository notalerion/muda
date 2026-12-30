// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Layouts
import "pages"

Rectangle {
    id: root

    property var control: null
    property var kit: null
    property var tokens: ({})
    property var strings: ({})
    property bool drawCard: false
    property bool interactive: false
    property string iconName: ""

    readonly property color cardBg: root.kit?.cardColor ?? "#0e0e0e"
    readonly property color cardHover: root.kit?.cardHover ?? "#1a1a1a"
    readonly property color cardBorder: root.kit?.cardBorderColor ?? "#262626"
    readonly property color fgColor: root.kit?.fg ?? "#f2f2f2"
    readonly property color subfgColor: root.kit?.subfg ?? "#8c8c8c"
    readonly property color accentColor: root.kit?.accent ?? "#d71921"
    readonly property color onBg: root.kit?.switchOnBg ?? "#f2f2f2"
    readonly property color onKnob: root.kit?.switchOnKnob ?? "#000000"
    readonly property color offBg: root.kit?.switchOffBg ?? "#0e0e0e"
    readonly property color offBorder: root.kit?.switchOffBorder ?? "#5c5c5c"
    readonly property color offKnob: root.kit?.switchOffKnob ?? "#8c8c8c"
    readonly property string fontFamily: root.kit?.fontFamily ?? "Space Grotesk"
    readonly property string monoFont: root.kit?.monoFont ?? "Space Mono"

    readonly property bool isChecked: Boolean(root.control?.checked ?? false)
    readonly property bool rowEnabled: root.control ? Boolean(root.control.enabled) : true
    readonly property bool hovered: root.interactive ? rowMouse.containsMouse : Boolean(root.control?.hovered ?? false)
    readonly property string titleText: String(root.control?.text ?? "")
    readonly property string subText: String(root.control?.subtext ?? "")

    color: root.drawCard
        ? (root.hovered ? root.cardHover : root.cardBg)
        : (root.hovered ? root.cardHover : "transparent")
    radius: root.kit?.cardRadius ?? 16
    border.width: root.drawCard ? (root.kit?.cardBorderWidth ?? 1) : 0
    border.color: root.drawCard ? root.cardBorder : "transparent"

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
        opacity: root.rowEnabled ? 1.0 : 0.42

        SettingsIcon {
            visible: root.iconName !== ""
            name: root.iconName
            size: 18
            color: root.fgColor
            accentColor: root.accentColor
            Layout.alignment: Qt.AlignVCenter
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 2

            Text {
                Layout.fillWidth: true
                text: root.titleText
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

        Text {
            text: root.isChecked ? String(root.strings?.on ?? "") : String(root.strings?.off ?? "")
            visible: text !== ""
            textFormat: Text.PlainText
            color: root.isChecked ? root.fgColor : root.subfgColor
            font {
                family: root.monoFont
                pixelSize: 11
                letterSpacing: 1.0
                capitalization: Font.AllUppercase
            }
            Layout.alignment: Qt.AlignVCenter
        }

        // Monochrome Nothing pill switch (44x24)
        Rectangle {
            id: pill

            implicitWidth: 44
            implicitHeight: 24
            radius: 12
            Layout.alignment: Qt.AlignVCenter
            color: root.isChecked ? root.onBg : root.offBg
            border.width: root.isChecked ? 0 : 1
            border.color: root.offBorder

            Behavior on color {
                ColorAnimation {
                    duration: 110
                }
            }

            Rectangle {
                width: 16
                height: 16
                radius: 8
                anchors.verticalCenter: parent.verticalCenter
                x: root.isChecked ? (pill.width - width - 4) : 4
                color: root.isChecked ? root.onKnob : root.offKnob

                Behavior on x {
                    NumberAnimation {
                        duration: 110
                        easing.type: Easing.OutCubic
                    }
                }
            }
        }
    }

    // Inside a row of the shell, which has the keyboard itself
    Rectangle {
        anchors.fill: parent
        visible: root.control?.visualFocus ?? false
        color: "transparent"
        radius: root.radius
        border.width: 2
        border.color: root.fgColor
    }

    Tap {
        id: rowMouse

        anchors.fill: parent
        visible: root.interactive
        enabled: root.interactive && root.rowEnabled
        cursorShape: Qt.PointingHandCursor
        onClicked: {
            if (!root.control)
                return;
            root.control.checked = !root.isChecked;
            if (typeof root.control.toggled === "function")
                root.control.toggled();
        }
    }
}
