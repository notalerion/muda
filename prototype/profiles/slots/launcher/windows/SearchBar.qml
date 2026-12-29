// SPDX-License-Identifier: GPL-3.0-or-later
// Adapted from end-4/dots-hyprland (modules/waffle/startMenu/SearchBar.qml), GPL-3.0.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../../../styles/windows"

FooterRectangle {
    id: root

    required property var services
    property real horizontalPadding: 32
    property real verticalPadding: 32
    property bool searching: inputField.text.trim().length > 0
    property alias searchInput: inputField
    property alias text: inputField.text

    signal accepted()

    function forceFocus(): void {
        inputField.forceActiveFocus();
    }

    implicitWidth: 358
    implicitHeight: outline.implicitHeight + root.verticalPadding + 12
    color: Looks.colors.bgPanelBody

    Rectangle {
        id: outline

        anchors {
            left: parent.left
            right: parent.right
            leftMargin: root.horizontalPadding - 1 // the pane adds its border
            rightMargin: root.horizontalPadding - 1
            top: parent.top
            topMargin: root.verticalPadding
        }
        implicitHeight: 32
        color: "transparent"
        radius: height / 2
        border {
            width: 1
            color: Looks.colors.bg0Border
        }

        Rectangle {
            anchors.fill: parent
            anchors.margins: 1
            radius: height / 2
            color: Looks.dark ? Looks.colors.inputBg : "#FFFFFF"

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 13
                anchors.rightMargin: 8
                spacing: 11

                FluentIcon {
                    icon: "search"
                    implicitSize: 19 // the glyph measures 13, as in Windows; the file has a margin
                }

                WTextInput {
                    id: inputField

                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignVCenter
                    verticalAlignment: TextInput.AlignVCenter

                    WText {
                        anchors {
                            left: parent.left
                            verticalCenter: parent.verticalCenter
                        }
                        visible: inputField.text.length === 0
                        text: root.services.i18n.tr("Search for apps and settings")
                        color: Looks.colors.accentUnfocused
                        font.pixelSize: Looks.font.pixelSize.large
                    }

                    onAccepted: root.accepted()
                }

                WBorderlessButton {
                    visible: inputField.text.length > 0
                    implicitWidth: 24
                    implicitHeight: 24
                    radius: 12
                    onClicked: {
                        inputField.text = "";
                        inputField.forceActiveFocus();
                    }

                    contentItem: Item {
                        FluentIcon {
                            anchors.centerIn: parent
                            icon: "dismiss"
                            implicitSize: 12
                        }
                    }
                }
            }
        }
    }
}
