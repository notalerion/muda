// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts

Rectangle {
    id: root

    property var nState: null
    property var pages: []
    property var kit: null
    property var tokens: ({})
    property var strings: ({})
    property string userName: ""
    property string userAvatar: ""
    property string appIcon: ""
    property var pageContent: null

    readonly property alias contentHost: contentSlot

    signal closeRequested
    signal popOutRequested

    readonly property bool compact: root.width < 680
    property bool drawerOpen: false

    readonly property color bgColor: root.kit?.bg ?? "#000000"
    readonly property color borderColor: root.kit?.windowBorder ?? "#2a2a2a"
    readonly property color dividerColor: root.kit?.dividerColor ?? "#1f1f1f"
    readonly property color fgColor: root.kit?.fg ?? "#f2f2f2"
    readonly property color subfgColor: root.kit?.subfg ?? "#8c8c8c"
    readonly property color navHover: root.kit?.navHover ?? "#141414"
    readonly property color accentColor: root.kit?.accent ?? "#d71921"
    readonly property color accentFg: root.kit?.accentFg ?? "#ffffff"
    readonly property color closeHover: root.kit?.closeHover ?? "#d71921"
    readonly property string dotFont: root.kit?.dotFont ?? "Doto"
    readonly property int navWidth: root.kit?.navWidth ?? 268

    onCompactChanged: {
        if (!root.compact)
            root.drawerOpen = false;
    }

    color: root.bgColor
    radius: 16
    border.width: 1
    border.color: root.borderColor
    clip: true

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        // Nothing header bar (46px): 8-dot emblem + Doto title + circular monochrome controls
        Item {
            Layout.fillWidth: true
            implicitHeight: 46

            RowLayout {
                anchors.left: parent.left
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                anchors.leftMargin: 16
                spacing: 10

                Rectangle {
                    visible: root.compact
                    implicitWidth: 30
                    implicitHeight: 30
                    radius: 15
                    color: menuArea.containsMouse ? root.navHover : "transparent"
                    border.width: 1
                    border.color: menuArea.containsMouse ? root.borderColor : "transparent"

                    SettingsIcon {
                        anchors.centerIn: parent
                        name: "menu"
                        size: 14
                        color: root.fgColor
                        accentColor: root.accentColor
                    }

                    MouseArea {
                        id: menuArea

                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.drawerOpen = !root.drawerOpen
                    }
                }

                // 8-dot circular emblem with single red center dot (matches DotMark.qml)
                Item {
                    implicitWidth: 20
                    implicitHeight: 20
                    Layout.alignment: Qt.AlignVCenter

                    Repeater {
                        model: 8

                        Rectangle {
                            required property int index
                            readonly property real angle: (index / 8) * Math.PI * 2

                            x: 10 + Math.cos(angle) * 7 - 1
                            y: 10 + Math.sin(angle) * 7 - 1
                            width: 2
                            height: 2
                            radius: 1
                            color: root.fgColor
                        }
                    }

                    Rectangle {
                        anchors.centerIn: parent
                        width: 5
                        height: 5
                        radius: 2.5
                        color: root.accentColor
                    }
                }

                Text {
                    text: String(root.strings?.appTitle ?? "")
                    visible: text !== ""
                    textFormat: Text.PlainText
                    color: root.fgColor
                    font {
                        family: root.dotFont
                        pixelSize: 16
                        weight: Font.Black
                        capitalization: Font.AllUppercase
                        letterSpacing: 1.2
                        variableAxes: ({ "ROND": 100, "wght": 900 })
                    }
                    Layout.alignment: Qt.AlignVCenter
                }
            }

            // Top-right circular Nothing caption buttons
            Row {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.rightMargin: 12
                spacing: 8

                // Pop-out button (shown only when embedded, not already a standalone window)
                Rectangle {
                    visible: root.nState !== null && !Boolean(root.nState.isWindow)
                    width: 30
                    height: 30
                    radius: 15
                    color: popArea.containsMouse ? root.navHover : "transparent"
                    border.width: 1
                    border.color: popArea.containsMouse ? root.borderColor : root.dividerColor

                    SettingsIcon {
                        anchors.centerIn: parent
                        name: "expand_content"
                        size: 14
                        color: root.fgColor
                        accentColor: root.accentColor
                    }

                    MouseArea {
                        id: popArea

                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.popOutRequested()
                    }
                }

                // Close button (30x30 circular pill; fills signature red #D71921 on hover)
                Rectangle {
                    id: closeBtn

                    width: 30
                    height: 30
                    radius: 15
                    color: closeArea.containsMouse ? root.closeHover : "transparent"
                    border.width: 1
                    border.color: closeArea.containsMouse ? root.closeHover : root.dividerColor

                    Behavior on color {
                        ColorAnimation {
                            duration: 90
                        }
                    }

                    SettingsIcon {
                        anchors.centerIn: parent
                        name: "close"
                        size: 14
                        color: closeArea.containsMouse ? root.accentFg : root.fgColor
                        accentColor: root.accentColor
                    }

                    MouseArea {
                        id: closeArea

                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.closeRequested()
                    }
                }
            }

            Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                height: 1
                color: root.dividerColor
            }
        }

        // Body: left NavPane + hairline divider + right page host
        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            RowLayout {
                anchors.fill: parent
                spacing: 0

                NavPane {
                    id: sideNav

                    visible: !root.compact
                    Layout.preferredWidth: root.navWidth
                    Layout.fillHeight: true
                    nState: root.nState
                    pages: root.pages
                    kit: root.kit
                    tokens: root.tokens
                    strings: root.strings
                    userName: root.userName
                    userAvatar: root.userAvatar
                }

                Rectangle {
                    visible: !root.compact
                    Layout.preferredWidth: 1
                    Layout.fillHeight: true
                    color: root.dividerColor
                }

                Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true

                    Item {
                        id: contentSlot

                        anchors.fill: parent
                        anchors.leftMargin: root.compact ? 16 : 32
                        anchors.rightMargin: root.compact ? 16 : 32
                        anchors.topMargin: 12
                        anchors.bottomMargin: 16
                    }
                }
            }

            // Compact portrait drawer scrim + overlay NavPane
            Rectangle {
                visible: root.compact && root.drawerOpen
                anchors.fill: parent
                color: "#80000000"

                MouseArea {
                    anchors.fill: parent
                    onClicked: root.drawerOpen = false
                }
            }

            Rectangle {
                visible: root.compact && root.drawerOpen
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                anchors.left: parent.left
                width: Math.min(root.navWidth, Math.round(root.width * 0.82))
                color: root.bgColor
                border.width: 1
                border.color: root.borderColor

                Loader {
                    anchors.fill: parent
                    active: root.compact && root.drawerOpen

                    sourceComponent: NavPane {
                        nState: root.nState
                        pages: root.pages
                        kit: root.kit
                        tokens: root.tokens
                        strings: root.strings
                        userName: root.userName
                        userAvatar: root.userAvatar
                        onPageSelected: root.drawerOpen = false
                    }
                }
            }
        }
    }
}
