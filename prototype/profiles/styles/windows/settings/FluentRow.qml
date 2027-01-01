// SPDX-License-Identifier: GPL-3.0-or-later
// From: InfoRow, SelectRow, StepperRow, ToggleRow, RowButton and TextFieldRow beside it, where each had it
// A row of Windows: something in front, a title, a line below it, and at the right the `place` for its control
import QtQuick
import QtQuick.Layouts
import ".." as Style

Rectangle {
    id: root

    property var control: null
    property var kit: null
    property var tokens: ({})

    property string heading: String(root.control?.label ?? "")
    property string note: String(root.control?.subtext ?? "")
    property string sign: root.signOf(root.control?.icon)
    property color subColor: root.subfgColor
    readonly property string picture: String(root.control?.picture ?? "")
    property Component leading: root.picture !== "" ? portrait : null
    property bool off: false
    property real endMargin: 16
    property bool drawCard: false
    property bool hovered: false
    property bool pressed: false
    property alias place: line.data

    readonly property color fgColor: root.kit.fg
    readonly property color subfgColor: root.kit.subfg
    readonly property string fontFamily: root.kit.fontFamily

    function signOf(name: var): string {
        return String(root.kit?.icon(name ?? "") ?? "");
    }

    implicitWidth: 360
    readonly property bool inset: Boolean(root.control?.inset)
    readonly property int room: root.inset ? 8 : 12
    readonly property real usualHeight: Math.max(root.inset ? 50 : 68, line.implicitHeight + root.room * 2)
    property int titleSize: 14
    property int titleWeight: Font.Normal

    implicitHeight: root.usualHeight
    color: root.pressed ? root.kit.cardPressed : root.hovered ? (root.drawCard ? root.kit.cardHover : root.kit.rowHover) : root.drawCard ? root.kit.cardColor : "transparent"
    radius: root.kit.cardRadius
    border.width: root.drawCard ? root.kit.cardBorderWidth : 0
    border.color: root.drawCard ? root.kit.cardBorderColor : "transparent"

    Component {
        id: portrait

        Item {
            implicitWidth: 32
            implicitHeight: 32

            Image {
                anchors.fill: parent
                source: root.picture
                sourceSize: Qt.size(64, 64)
                asynchronous: root.picture.startsWith("file:") // image://icon/ only in the main thread: QIcon
                fillMode: Image.PreserveAspectFit
            }
        }
    }

    RowLayout {
        id: line

        anchors.fill: parent
        anchors.leftMargin: root.inset && root.leading === null && root.sign === "" ? root.kit.insetWords : 16
        anchors.rightMargin: root.endMargin
        anchors.topMargin: root.room
        anchors.bottomMargin: root.room
        spacing: 20
        opacity: root.off ? 0.45 : 1

        Loader {
            visible: active
            active: root.leading !== null
            sourceComponent: root.leading
            Layout.alignment: Qt.AlignVCenter
        }

        SettingsIcon {
            visible: root.leading === null && root.sign !== ""
            name: root.sign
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
                text: root.heading
                textFormat: Text.PlainText
                color: root.fgColor
                font.family: root.fontFamily
                font.pixelSize: Style.Looks.text(root.titleSize)
                font.weight: root.titleWeight
                wrapMode: Text.Wrap
            }

            Text {
                Layout.fillWidth: true
                visible: root.note !== ""
                text: root.note
                textFormat: Text.PlainText
                color: root.subColor
                font.family: root.fontFamily
                font.pixelSize: Style.Looks.text(12)
                wrapMode: Text.Wrap
            }
        }
    }
}
