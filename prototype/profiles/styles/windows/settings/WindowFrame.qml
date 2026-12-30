// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import ".."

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

    readonly property color bgColor: root.kit?.bg ?? "#202020"
    readonly property color borderColor: root.kit?.windowBorder ?? "#3d3d3d"
    readonly property color fgColor: root.kit?.fg ?? "#ffffff"
    readonly property color subfgColor: root.kit?.subfg ?? "#c8c8c8"
    readonly property color navHover: root.kit?.navHover ?? "#2b2b2b"
    readonly property color closeHover: root.kit?.closeHover ?? "#c42b1c"
    readonly property string fontFamily: root.kit?.fontFamily ?? "Noto Sans"
    readonly property int navWidth: root.kit?.navWidth ?? 312

    onCompactChanged: {
        if (!root.compact)
            root.drawerOpen = false;
    }

    // As a window the compositor draws corners and border; as a panel we do
    readonly property bool ownWindow: Boolean(root.nState?.isWindow)
    readonly property var hostWindow: root.ownWindow ? root.QsWindow.window : null

    function toggleMaximized(): void {
        if (root.hostWindow)
            root.hostWindow.maximized = !root.hostWindow.maximized;
        else
            root.popOutRequested();
    }

    color: root.kit?.windowBase ?? root.bgColor
    radius: root.ownWindow ? 0 : 8
    border.width: root.ownWindow ? 0 : 1
    border.color: root.borderColor
    clip: true

    MicaBackground {
        anchors.fill: parent
        radius: root.radius
        focused: root.Window.active || !root.ownWindow
        screenName: root.nState?.screen?.name ?? ""
        screenWidth: root.nState?.screen?.width ?? 1920
        screenHeight: root.nState?.screen?.height ?? 1080
        // Wayland does not tell a window its place; the middle, where it opens, is close enough
        windowX: Math.max(0, Math.round((screenWidth - width) / 2))
        windowY: Math.max(0, Math.round((screenHeight - height) / 2))
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        // Title bar: 48 px, its caption buttons 46x32 in the corner
        Item {
            Layout.fillWidth: true
            implicitHeight: 48

            MouseArea {
                anchors.fill: parent
                onPressed: root.hostWindow?.startSystemMove()
                onDoubleClicked: root.toggleMaximized()
            }

            RowLayout {
                anchors.left: parent.left
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                anchors.leftMargin: 4
                spacing: 6

                Rectangle {
                    readonly property bool usable: Boolean(root.nState?.canGoBack)

                    implicitWidth: 40
                    implicitHeight: 36
                    radius: 4
                    color: backArea.containsMouse && usable ? root.navHover : "transparent"

                    SettingsIcon {
                        anchors.centerIn: parent
                        name: "arrow_back"
                        size: 16
                        color: root.fgColor
                        opacity: parent.usable ? 1 : 0.36
                    }

                    MouseArea {
                        id: backArea

                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: {
                            if (parent.usable)
                                root.nState.goBack();
                        }
                    }
                }

                Rectangle {
                    visible: root.compact
                    implicitWidth: 32
                    implicitHeight: 28
                    radius: 4
                    color: menuArea.containsMouse ? root.navHover : "transparent"

                    SettingsIcon {
                        anchors.centerIn: parent
                        name: "menu"
                        size: 16
                        color: root.fgColor
                    }

                    MouseArea {
                        id: menuArea

                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: root.drawerOpen = !root.drawerOpen
                    }
                }

                Text {
                    text: String(root.strings?.appTitle ?? "")
                    visible: text !== ""
                    color: root.fgColor
                    font.family: root.fontFamily
                    font.pixelSize: 12
                    font.weight: Font.Normal
                }
            }

            // Flush top-right Windows 11 caption button strip (46x32 px, 10px 1px-stroke glyphs)
            Row {
                anchors.top: parent.top
                anchors.right: parent.right
                spacing: 0

                // Minimize (46x32)
                Rectangle {
                    width: 46
                    height: 32
                    color: minArea.containsMouse ? root.navHover : "transparent"

                    Rectangle {
                        anchors.centerIn: parent
                        width: 10
                        height: 1
                        color: root.fgColor
                    }

                    MouseArea {
                        id: minArea

                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: {
                            if (root.ownWindow)
                                Quickshell.execDetached(["hyprctl", "eval", "require('hyprland.minimize').minimize()"]);
                            else
                                root.closeRequested();
                        }
                    }
                }

                // Maximize / Pop-out (46x32)
                Rectangle {
                    width: 46
                    height: 32
                    color: maxArea.containsMouse ? root.navHover : "transparent"

                    Rectangle {
                        anchors.centerIn: parent
                        width: 10
                        height: 10
                        color: "transparent"
                        border.width: 1
                        border.color: root.fgColor
                        radius: 1
                    }

                    MouseArea {
                        id: maxArea

                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: root.toggleMaximized()
                    }
                }

                // Close (46x32, #C42B1C hover, white 10px 1px-stroke X, 8px top-right radius)
                Rectangle {
                    width: 46
                    height: 32
                    topRightRadius: root.radius
                    color: closeArea.containsMouse ? root.closeHover : "transparent"

                    Canvas {
                        anchors.centerIn: parent
                        width: 10
                        height: 10
                        property color strokeCol: closeArea.containsMouse ? "#ffffff" : root.fgColor
                        onStrokeColChanged: requestPaint()
                        onPaint: {
                            const ctx = getContext("2d");
                            ctx.clearRect(0, 0, width, height);
                            ctx.strokeStyle = strokeCol;
                            ctx.lineWidth = 1;
                            ctx.beginPath();
                            ctx.moveTo(0.5, 0.5);
                            ctx.lineTo(9.5, 9.5);
                            ctx.moveTo(9.5, 0.5);
                            ctx.lineTo(0.5, 9.5);
                            ctx.stroke();
                        }
                    }

                    MouseArea {
                        id: closeArea

                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: root.closeRequested()
                    }
                }
            }
        }

        // Body: left NavigationView + right page host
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

                Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true

                    Item {
                        id: contentSlot

                        anchors.fill: parent
                        anchors.leftMargin: root.compact ? 16 : 14
                        anchors.rightMargin: root.compact ? 16 : 26
                    }
                }
            }

            // Compact portrait drawer scrim + overlay NavPane
            Rectangle {
                visible: root.compact && root.drawerOpen
                anchors.fill: parent
                color: "transparent" // Windows does not darken the page behind the menu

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
