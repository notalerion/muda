// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import ".."
import "pages"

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

    // Hyprland calls every window maximized; the size tells the truth
    readonly property bool filled: root.hostWindow?.screen ? root.width >= root.hostWindow.screen.width - 24 : false

    function toggleMaximized(): void {
        if (root.hostWindow)
            Looks.services?.wm?.toggleMaximizeWindow("");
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
                onDoubleClicked: root.toggleMaximized()

                DragHandler {
                    target: null
                    dragThreshold: 4
                    onActiveChanged: {
                        if (active)
                            root.hostWindow?.startSystemMove();
                    }
                }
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

                    Tap {
                        id: backArea

                        activeFocusOnTab: parent.usable

                        anchors.fill: parent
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

                    Tap {
                        id: menuArea

                        anchors.fill: parent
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

            // Caption buttons of Windows 11, 46x32, in the corner
            Row {
                anchors.top: parent.top
                anchors.right: parent.right
                spacing: 0

                Repeater {
                    model: ["minimize", "maximize", "close"]

                    Rectangle {
                        id: caption

                        required property string modelData
                        readonly property bool closes: modelData === "close"

                        function use(): void {
                            if (caption.closes)
                                root.closeRequested();
                            else if (caption.modelData === "maximize")
                                root.toggleMaximized();
                            else if (root.ownWindow)
                                Looks.services?.wm?.minimizeWindow("");
                            else
                                root.closeRequested();
                        }

                        width: 46
                        height: 32
                        topRightRadius: closes ? root.radius : 0
                        color: !captionArea.containsMouse ? "transparent" : closes ? (captionArea.pressed ? "#b62d1f" : root.closeHover) : captionArea.pressed ? Qt.alpha(root.navHover, 0.67) : root.navHover

                        FluentIcon {
                            anchors.centerIn: parent
                            icon: `caption-${caption.modelData === "maximize" && root.filled ? "restore" : caption.modelData}`
                            implicitSize: 16 // 10 of them are drawn
                            color: caption.closes && captionArea.containsMouse ? "#ffffff" : root.fgColor
                        }

                        MouseArea {
                            id: captionArea

                            anchors.fill: parent
                            hoverEnabled: true
                            onClicked: caption.use()
                        }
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
