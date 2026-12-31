// SPDX-License-Identifier: GPL-3.0-or-later
// Caelestia default-style wallpaper picker:
// per-screen / portrait-aware wallpaper browser consuming services.wallpaper with zero idle wakeups.
pragma ComponentBehavior: Bound

import QtQuick
import qs.pieces

WallpaperSurface {
    id: root

    readonly property bool lightMode: (root.tokens?.mode ?? "dark") === "light"

    readonly property color bgCol: root.tokens?.bg ?? (root.lightMode ? "#f5f4f8" : "#141318")
    readonly property color surfCol: root.tokens?.surface ?? (root.lightMode ? "#ffffff" : "#1f1e25")
    readonly property color surfAltCol: root.lightMode ? "#ebe8f2" : "#292731"
    readonly property color fgCol: root.tokens?.fg ?? (root.lightMode ? "#1b1a20" : "#e6e1e9")
    readonly property color mutedCol: root.tokens?.muted ?? (root.lightMode ? "#666270" : "#96909e")
    readonly property color accentCol: root.tokens?.accent ?? "#cba6f7"
    readonly property color accentInkCol: root.lightMode ? "#ffffff" : "#1d1528"
    readonly property color borderCol: root.tokens?.border ?? (root.lightMode ? "#dad5e2" : "#34313e")

    readonly property int panelRadius: Math.max(16, Number(root.tokens?.radius ?? 24))
    readonly property int panelWidth: Math.max(320, Math.min(Number(root.tokens?.width ?? 760), Math.max(320, root.width - 36)))
    readonly property int panelHeight: Math.max(280, Math.min(Number(root.tokens?.height ?? 520), Math.max(280, root.height - 64)))
    cols: Math.max(2, Math.min(4, Math.floor((root.panelWidth - 44) / 176)))

    style: "default"

    content: FocusScope {
        focus: root.alive

        Rectangle {
            anchors.fill: parent
            color: Qt.rgba(0, 0, 0, 0.45)

            MouseArea {
                anchors.fill: parent
                onClicked: root.choice.back()
            }
        }

        Rectangle {
            id: card

            anchors.centerIn: parent
            width: root.panelWidth
            height: root.panelHeight
            radius: root.panelRadius
            color: root.bgCol
            border {
                width: 1
                color: root.borderCol
            }

            MouseArea {
                anchors.fill: parent
            }

            Column {
                anchors {
                    fill: parent
                    margins: 20
                }
                spacing: 12

                // Header + Search + Random
                Row {
                    width: parent.width
                    spacing: 10

                    Rectangle {
                        width: parent.width - randomBtn.width - applyBtn.width - 20
                        height: 38
                        radius: 19
                        color: root.surfCol
                        border {
                            width: 1
                            color: searchInput.activeFocus ? root.accentCol : root.borderCol
                        }

                        TextInput {
                            id: searchInput

                            anchors {
                                fill: parent
                                leftMargin: 16
                                rightMargin: 16
                            }
                            verticalAlignment: TextInput.AlignVCenter
                            clip: true
                            color: root.fgCol
                            selectionColor: root.accentCol
                            selectedTextColor: root.accentInkCol
                            font.pixelSize: 14
                            Component.onCompleted: forceActiveFocus()
                            onTextChanged: root.choice.query = searchInput.text

                            Text {
                                visible: searchInput.text.length === 0
                                anchors.verticalCenter: parent.verticalCenter
                                textFormat: Text.PlainText
                                text: root.tr("Search wallpapers…")
                                font.pixelSize: 14
                                color: root.mutedCol
                            }

                            Keys.onPressed: event => root.typed(event, searchInput)
                        }
                    }

                    PillButton {
                        id: randomBtn

                        text: root.tr("Random")
                        highlighted: false
                        onClicked: root.choice.random()
                    }

                    PillButton {
                        id: applyBtn

                        text: root.tr("Apply")
                        highlighted: true
                        onClicked: root.choice.take()
                    }
                }

                // Target scope + Orientation filter row
                Row {
                    width: parent.width
                    spacing: 8

                    PillButton {
                        text: root.tr("All screens")
                        highlighted: !root.choice.onlyHere
                        compact: true
                        onClicked: root.choice.onlyHere = false
                    }

                    PillButton {
                        text: root.screenName !== ""
                            ? `${root.tr("Only")} ${root.screenName}${root.choice.upright ? " (" + root.tr("Portrait") + ")" : ""}`
                            : root.tr("This screen")
                        highlighted: root.choice.onlyHere
                        compact: true
                        onClicked: root.choice.onlyHere = true
                    }

                    PillButton {
                        visible: root.choice.hasOwn
                        text: root.tr("Use global")
                        highlighted: false
                        compact: true
                        onClicked: root.choice.dropOwn()
                    }

                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 1
                        height: 18
                        color: root.borderCol
                    }

                    Repeater {
                        model: [["", root.tr("Any")], ["portrait", root.tr("Portrait")], ["landscape", root.tr("Landscape")]]

                        PillButton {
                            required property var modelData

                            text: modelData[1]
                            highlighted: root.choice.shape === modelData[0]
                            compact: true
                            onClicked: root.choice.shape = modelData[0]
                        }
                    }
                }

                // Category pills when subfolders exist
                ListView {
                    visible: root.choice.groups.length > 0
                    width: parent.width
                    height: 30
                    orientation: ListView.Horizontal
                    spacing: 6
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    model: ["", ...root.choice.groups]

                    delegate: PillButton {
                        required property string modelData

                        text: modelData || root.tr("All")
                        highlighted: root.choice.group === modelData
                        compact: true
                        onClicked: root.choice.group = modelData
                    }
                }

                WallpaperGrid {
                    id: grid

                    width: parent.width
                    height: Math.max(120, parent.height - y)
                    spacing: 10
                    panel: root
                    tile: WallpaperTile {
                        id: tile

                        width: grid.tileWidth
                        height: 126
                        radius: 14
                        edge: 3
                        foot: 28
                        cursor: Qt.PointingHandCursor
                        panel: root
                        color: root.surfCol
                        border.color: tile.chosen ? root.accentCol : root.borderCol

                        Rectangle {
                            anchors {
                                left: parent.left
                                right: parent.right
                                bottom: parent.bottom
                            }
                            height: tile.foot
                            color: tile.chosen ? root.surfAltCol : root.surfCol

                            Text {
                                x: 10
                                anchors.verticalCenter: parent.verticalCenter
                                width: parent.width - x - (tile.worn ? 24 : 16)
                                textFormat: Text.PlainText
                                elide: Text.ElideRight
                                text: tile.label
                                font.pixelSize: 12
                                color: root.fgCol
                            }

                            Rectangle {
                                visible: tile.worn
                                anchors {
                                    right: parent.right
                                    rightMargin: 10
                                    verticalCenter: parent.verticalCenter
                                }
                                width: 8
                                height: 8
                                radius: 4
                                color: root.accentCol
                            }
                        }
                    }
                }
            }
        }
    }

    component PillButton: Rectangle {
        id: btn

        property string text: ""
        property bool highlighted: false
        property bool compact: false

        signal clicked

        width: btnText.implicitWidth + (btn.compact ? 22 : 28)
        height: btn.compact ? 28 : 38
        radius: height / 2
        color: btn.highlighted ? root.accentCol : root.surfCol
        border {
            width: 1
            color: btn.highlighted ? root.accentCol : root.borderCol
        }

        Text {
            id: btnText

            anchors.centerIn: parent
            textFormat: Text.PlainText
            text: btn.text
            font.pixelSize: btn.compact ? 12 : 13
            color: btn.highlighted ? root.accentInkCol : root.fgCol
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: btn.clicked()
        }
    }
}
