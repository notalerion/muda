// SPDX-License-Identifier: GPL-3.0-or-later
// The Background page of Windows 11 as a window of its own, metrics: docs/tasks/46-strict.md
pragma ComponentBehavior: Bound

import QtQuick
import qs.pieces as Pieces
import "../../../styles/windows"

Pieces.WallpaperSurface {
    id: root

    readonly property int winWidth: Math.max(340, Math.min(Number(root.tokens?.width ?? 760), Math.max(340, root.width - 32)))
    readonly property int winHeight: Math.max(360, Math.min(Number(root.tokens?.height ?? 560), Math.max(360, root.height - 84)))
    cols: Math.max(2, Math.min(4, Math.floor((root.winWidth - 52) / 168)))

    function syncTheme(): void {
        Looks.sync(root.tokens, root.services, root.bus);
    }

    style: "windows"

    Component.onCompleted: root.syncTheme()
    onTokensChanged: root.syncTheme()

    Connections {
        target: root.services?.profile ?? null

        function onModeChanged(): void {
            root.syncTheme();
        }
    }

    content: FocusScope {
        focus: root.alive

        MouseArea {
            anchors.fill: parent
            onClicked: root.choice.back()
        }

        WRectangularShadow {
            visible: root.alive
            target: winFrame
        }

        Rectangle {
            id: winFrame

            x: Math.round((root.width - width) / 2)
            y: Math.max(16, Math.round((root.height - 48 - height) / 2))
            width: root.winWidth
            height: root.winHeight
            radius: 8
            color: Looks.colors.bg0Base
            border {
                width: 1
                color: Looks.colors.bg0Border
            }

            MouseArea {
                anchors.fill: parent
            }

            Item {
                id: titleBar

                width: parent.width
                height: 32

                FluentIcon {
                    x: 12
                    anchors.verticalCenter: parent.verticalCenter
                    icon: "image"
                    implicitSize: 16
                }

                WText {
                    x: 36
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.tr("Settings — Personalization > Background")
                    color: Looks.colors.subfg
                }

                CloseButton {
                    anchors.right: parent.right
                    implicitWidth: 46
                    topRightRadius: Looks.radius.large
                    focusPolicy: Qt.NoFocus
                    onClicked: root.choice.back()
                }
            }

            Column {
                id: bodyCol

                anchors {
                    top: titleBar.bottom
                    topMargin: 12
                    left: parent.left
                    right: parent.right
                    bottom: footerBar.top
                    leftMargin: 24
                    rightMargin: 24
                    bottomMargin: 12
                }
                spacing: 12

                Row {
                    id: heroRow

                    width: parent.width
                    height: 84
                    spacing: 16

                    Rectangle {
                        width: root.choice.upright ? 56 : 132
                        height: 80
                        anchors.verticalCenter: parent.verticalCenter
                        radius: 6
                        color: Looks.colors.bg2Base
                        border {
                            width: 2
                            color: Looks.colors.bg2Border
                        }
                        clip: true

                        Image {
                            anchors {
                                fill: parent
                                margins: 2
                            }
                            source: root.alive ? root.small(root.choice.current?.path ?? root.choice.live) : ""
                            sourceSize: Qt.size(132, 80)
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            cache: false
                        }
                    }

                    Column {
                        width: parent.width - (root.choice.upright ? 56 : 132) - 16
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 4

                        WText {
                            text: root.tr("Background")
                            font.pixelSize: 20
                            font.weight: Looks.font.weight.strong
                        }

                        WText {
                            width: parent.width
                            elide: Text.ElideRight
                            text: root.choice.current ? `${root.choice.current.baseName} (${root.services.wallpaper.shapeOf(root.choice.current.path)})` : root.tr("Choose a photo for your desktop")
                            font.pixelSize: Looks.font.pixelSize.large
                            color: Looks.colors.fg1
                        }

                        WText {
                            width: parent.width
                            elide: Text.ElideRight
                            text: root.choice.onlyHere ? `${root.tr("Target")}: ${root.screenName}${root.choice.upright ? " · " + root.tr("Rotated portrait") : ""}` : root.tr("Target: All monitors")
                            color: Looks.colors.subfg
                        }
                    }
                }

                Row {
                    width: parent.width
                    spacing: 8

                    WTextField {
                        id: search

                        width: parent.width - shuffle.width - 8
                        height: 34
                        leftPadding: 34
                        font.pixelSize: Looks.font.pixelSize.large
                        placeholderText: root.tr("Find a photo")
                        Component.onCompleted: forceActiveFocus()
                        onTextChanged: root.choice.query = text
                        Keys.onPressed: event => root.typed(event, search)

                        FluentIcon {
                            x: 10
                            anchors.verticalCenter: parent.verticalCenter
                            icon: "search"
                            implicitSize: 16
                            color: Looks.colors.subfg
                        }
                    }

                    DialogButton {
                        id: shuffle

                        height: 34
                        icon.name: "arrow-sync"
                        text: root.tr("Random photo")
                        onClicked: root.choice.random()
                    }
                }

                Row {
                    width: parent.width
                    height: 30
                    spacing: 6

                    WinFilterTab {
                        labelText: root.tr("All monitors")
                        selected: !root.choice.onlyHere
                        onClicked: root.choice.onlyHere = false
                    }

                    WinFilterTab {
                        labelText: root.screenName !== ""
                            ? `${root.tr("Only")} ${root.screenName}`
                            : root.tr("This monitor")
                        selected: root.choice.onlyHere
                        onClicked: root.choice.onlyHere = true
                    }

                    WinFilterTab {
                        visible: root.choice.hasOwn
                        labelText: root.tr("Reset monitor")
                        selected: false
                        onClicked: root.choice.dropOwn()
                    }

                    WinFilterTab {
                        labelText: root.tr("Adjust position")
                        selected: false
                        onClicked: root.choice.adjust()
                    }

                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 1
                        height: 16
                        color: Looks.colors.bgPanelSeparator
                    }

                    Repeater {
                        model: [["", root.tr("All ratios")], ["portrait", root.tr("Portrait")], ["landscape", root.tr("Landscape")]]

                        WinFilterTab {
                            required property var modelData

                            labelText: modelData[1]
                            selected: root.choice.shape === modelData[0]
                            onClicked: root.choice.shape = modelData[0]
                        }
                    }
                }

                ListView {
                    visible: root.choice.groups.length > 0
                    width: parent.width
                    height: 28
                    orientation: ListView.Horizontal
                    spacing: 6
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    model: ["", ...root.choice.groups]

                    delegate: WinFilterTab {
                        required property string modelData

                        labelText: modelData || root.tr("All photos")
                        selected: root.choice.group === modelData
                        onClicked: root.choice.group = modelData
                    }
                }

                Pieces.WallpaperGrid {
                    id: grid

                    width: parent.width
                    height: Math.max(100, parent.height - y)
                    spacing: 8
                    panel: root
                    tile: Pieces.WallpaperTile {
                        id: tile

                        width: grid.tileWidth
                        height: 112
                        radius: Looks.radius.medium
                        panel: root
                        color: tile.hovered ? Looks.colors.bg2Hover : Looks.colors.bg1Base
                        border.color: tile.chosen ? Looks.colors.accent : Looks.colors.bg1Border

                        Rectangle {
                            visible: tile.worn
                            anchors {
                                top: parent.top
                                right: parent.right
                                margins: 6
                            }
                            width: 20
                            height: 20
                            radius: Looks.radius.medium
                            color: Looks.colors.accent

                            FluentIcon {
                                anchors.centerIn: parent
                                icon: "checkmark"
                                implicitSize: 16
                                color: Looks.colors.accentFg
                            }
                        }

                        Rectangle {
                            anchors {
                                left: parent.left
                                right: parent.right
                                bottom: parent.bottom
                            }
                            height: tile.foot
                            color: Looks.colors.bg1Base

                            WText {
                                x: 8
                                anchors.verticalCenter: parent.verticalCenter
                                width: parent.width - 16
                                elide: Text.ElideRight
                                text: tile.label
                            }
                        }
                    }
                }
            }

            Rectangle {
                id: footerBar

                anchors {
                    left: parent.left
                    right: parent.right
                    bottom: parent.bottom
                }
                height: 48
                bottomLeftRadius: 8
                bottomRightRadius: 8
                topLeftRadius: 0
                topRightRadius: 0
                color: Looks.colors.bgPanelFooterBase

                Rectangle {
                    anchors {
                        top: parent.top
                        left: parent.left
                        right: parent.right
                    }
                    height: 1
                    color: Looks.colors.bgPanelSeparator
                }

                Row {
                    anchors {
                        right: parent.right
                        rightMargin: 24
                        verticalCenter: parent.verticalCenter
                    }
                    spacing: 8

                    DialogButton {
                        checked: true
                        text: root.tr("Choose picture")
                        onClicked: root.choice.take()
                    }

                    DialogButton {
                        text: root.tr("Cancel")
                        onClicked: root.choice.back()
                    }
                }
            }
        }
    }

    component DialogButton: WBorderedButton {
        implicitWidth: Math.max(88, contentItem.implicitWidth + 24)
        implicitHeight: 32
        horizontalPadding: 12
        buttonSpacing: 6
        horizontalAlignment: Text.AlignHCenter
        focusPolicy: Qt.NoFocus
    }

    component WinFilterTab: Rectangle {
        id: filterTab

        property string labelText: ""
        property bool selected: false

        signal clicked

        width: tabLabel.implicitWidth + 20
        height: 28
        radius: 4
        color: filterTab.selected
            ? Looks.colors.bg2Active
            : (tabMouse.containsMouse ? Looks.colors.bg2Hover : Looks.colors.bg1Base)
        border {
            width: 1
            color: filterTab.selected ? Looks.colors.accent : Looks.colors.bg1Border
        }

        WText {
            id: tabLabel

            anchors.centerIn: parent
            text: filterTab.labelText
            font.weight: filterTab.selected ? Looks.font.weight.strong : Looks.font.weight.regular
        }

        Rectangle {
            visible: filterTab.selected
            anchors {
                horizontalCenter: parent.horizontalCenter
                bottom: parent.bottom
                bottomMargin: 1
            }
            width: 16
            height: 2
            radius: 1
            color: Looks.colors.accent
        }

        MouseArea {
            id: tabMouse

            anchors.fill: parent
            hoverEnabled: true
            onClicked: filterTab.clicked()
        }
    }
}
