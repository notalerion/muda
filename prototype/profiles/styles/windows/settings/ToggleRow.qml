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

    readonly property color cardBg: root.kit?.cardColor ?? "#2b2b2b"
    readonly property color cardHover: root.kit?.cardHover ?? "#323232"
    readonly property color rowHover: root.kit?.rowHover ?? "#08ffffff"
    readonly property color cardBorder: root.kit?.cardBorderColor ?? "#353535"
    readonly property color fgColor: root.kit?.fg ?? "#ffffff"
    readonly property color subfgColor: root.kit?.subfg ?? "#c8c8c8"
    readonly property color accentColor: root.kit?.accent ?? "#4cc2ff"
    readonly property color accentFg: root.kit?.accentFg ?? "#000000"
    readonly property color offBg: root.kit?.switchOffBg ?? "#202020"
    readonly property color offBorder: root.kit?.switchOffBorder ?? "#9e9e9e"
    readonly property color offKnob: root.kit?.switchOffKnob ?? "#d0d0d0"
    readonly property string fontFamily: root.kit?.fontFamily ?? "Noto Sans"

    readonly property bool isChecked: Boolean(root.control?.checked ?? false)
    readonly property bool rowEnabled: root.control ? Boolean(root.control.enabled) : true
    readonly property bool hovered: root.interactive ? rowMouse.containsMouse : Boolean(root.control?.hovered ?? false)
    readonly property string titleText: String(root.control?.text ?? "")
    readonly property string subText: String(root.control?.subtext ?? "")
    readonly property string picture: String(root.control?.picture ?? "")

    color: root.drawCard
        ? (root.hovered ? root.cardHover : root.cardBg)
        : (root.hovered ? root.rowHover : "transparent")
    radius: root.kit?.cardRadius ?? 4
    border.width: root.drawCard ? (root.kit?.cardBorderWidth ?? 1) : 0
    border.color: root.drawCard ? root.cardBorder : "transparent"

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
        opacity: root.rowEnabled ? 1.0 : 0.45

        Image {
            visible: root.picture !== ""
            source: root.picture
            sourceSize: Qt.size(64, 64)
            asynchronous: root.picture.startsWith("file:") // image://icon/ only in the main thread: QIcon
            fillMode: Image.PreserveAspectFit
            Layout.preferredWidth: 32
            Layout.preferredHeight: 32
            Layout.rightMargin: -4
            Layout.alignment: Qt.AlignVCenter
        }

        SettingsIcon {
            visible: root.iconName !== ""
            name: root.iconName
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
                text: root.titleText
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

        Text {
            text: root.isChecked ? String(root.strings?.on ?? "") : String(root.strings?.off ?? "")
            visible: text !== ""
            color: root.fgColor
            font.family: root.fontFamily
            font.pixelSize: 14
            Layout.rightMargin: -8
            Layout.alignment: Qt.AlignVCenter
        }

        // Fluent 2 pill switch (40x20)
        Rectangle {
            id: pill

            implicitWidth: 40
            implicitHeight: 20
            radius: 10
            Layout.alignment: Qt.AlignVCenter
            color: root.isChecked ? root.accentColor : root.offBg
            border.width: root.isChecked ? 0 : 1
            border.color: root.offBorder

            Behavior on color {
                ColorAnimation {
                    duration: 110
                }
            }

            Rectangle {
                width: 12
                height: 12
                radius: 6
                anchors.verticalCenter: parent.verticalCenter
                x: root.isChecked ? (pill.width - width - 4) : 4
                color: root.isChecked ? root.accentFg : root.offKnob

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
        onClicked: {
            if (!root.control)
                return;
            root.control.checked = !root.isChecked;
            if (typeof root.control.toggled === "function")
                root.control.toggled();
        }
    }
}
