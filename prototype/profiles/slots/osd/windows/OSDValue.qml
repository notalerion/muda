// Adapted from end-4/dots-hyprland (waffle/onScreenDisplay/OSDValue.qml), GPL-3.0-only.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../../../styles/windows"

// Fades in while it rises a little, and fades out where it is
Item {
    id: root

    required property string iconName
    required property real value
    property bool iconFilled: false
    property string words: ""
    property real loudest: 1
    property bool barAtBottom: true
    property bool showNumber: true
    property bool leaving: false
    property bool risen: false

    implicitWidth: pane.implicitWidth + 24
    implicitHeight: pane.implicitHeight + 24
    Component.onCompleted: root.risen = true

    WPane {
        id: pane

        property real offsetY: root.risen ? 0 : (root.barAtBottom ? 12 : -12)

        anchors.centerIn: parent
        opacity: root.risen && !root.leaving ? 1 : 0
        transform: Translate {
            y: pane.offsetY
        }

        Behavior on opacity {
            Move {
                duration: Motion.panelOut
                curve: Motion.exit
            }
        }
        Behavior on offsetY {
            Move {
                duration: Motion.menuIn
                curve: Motion.enter
            }
        }

        borderColor: Looks.colors.ambientShadow

        contentItem: Item {
            implicitWidth: root.words !== "" ? line.implicitWidth + 24 : root.showNumber ? 190 : 168
            implicitHeight: 44

            RowLayout {
                id: line

                anchors.fill: parent
                anchors.margins: 12
                spacing: 12

                FluentIcon {
                    Layout.alignment: Qt.AlignVCenter
                    genuine: true
                    icon: root.iconName
                    filled: root.iconFilled
                    implicitSize: 16
                }

                WText {
                    visible: root.words !== ""
                    text: root.words
                }

                WProgressBar {
                    visible: root.words === ""
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignVCenter
                    Layout.rightMargin: root.showNumber ? 0 : 3
                    to: root.loudest
                    value: root.value
                }

                WTextWithFixedWidth {
                    visible: root.showNumber
                    longestText: "100"
                    text: String(Math.round(root.value * 100))
                    horizontalAlignment: Text.AlignHCenter
                }
            }
        }
    }
}
