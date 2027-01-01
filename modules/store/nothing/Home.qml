// SPDX-License-Identifier: GPL-3.0-or-later
// The program of the day with its name in dots, then the rows: six programs each, the rest behind "All"
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls.Basic
import "parts" as Parts
import "parts/parts" as Dots

Flickable {
    id: root

    property var ui: null
    readonly property var model: ui.model
    readonly property var day: model.hero ?? null
    readonly property var hero: model.appById[day?.id ?? ""] ?? null
    readonly property bool wide: width > 640

    contentHeight: all.height + 40
    boundsBehavior: Flickable.StopAtBounds
    clip: true
    ScrollBar.vertical: Dots.Bar {
        ui: root.ui
    }

    Column {
        id: all

        x: 24
        y: 8
        width: parent.width - 48
        spacing: 28

        Rectangle {
            visible: root.hero !== null
            width: parent.width
            height: root.wide ? 300 : 330
            radius: 24
            color: root.ui.card
            border.color: root.ui.line

            MouseArea {
                id: over

                anchors.fill: parent
                hoverEnabled: true
                onClicked: root.model.visit("app", root.hero.id)
            }

            Picture {
                id: shot

                x: root.wide ? parent.width - width - 12 : 12
                y: 12
                width: root.wide ? Math.round(parent.width * 0.54) : parent.width - 24
                height: root.wide ? parent.height - 24 : 160
                ui: root.ui
                icon: false
                fill: true
                alive: over.containsMouse
                model: root.model
                instead: root.hero?.icon ?? ""
                shotOf: root.day?.picture?.key ?? ""
                shotIndex: root.day?.picture?.index ?? 0
                shotSize: "large"
                letter: root.hero?.name ?? ""
            }

            Column {
                id: words

                x: 24
                y: root.wide ? 28 : 188
                width: (root.wide ? shot.x : parent.width) - 48
                spacing: 10

                Dots.Words {
                    ui: root.ui
                    size: 11
                    mono: true
                    color: root.ui.dim
                    text: root.model.tr("Today").toUpperCase()
                }

                Dots.Digits {
                    width: parent.width
                    ui: root.ui
                    size: root.wide ? 44 : 32
                    fontSizeMode: Text.HorizontalFit
                    minimumPixelSize: 20
                    text: root.hero?.name ?? ""
                    Accessible.role: Accessible.Heading
                }

                Dots.Words {
                    width: parent.width - (root.wide ? 0 : get.width + 12)
                    ui: root.ui
                    size: 14
                    color: root.ui.dim
                    wrapMode: Text.Wrap
                    maximumLineCount: root.wide ? 4 : 2
                    text: root.day?.line || root.hero?.summary || ""
                }
            }

            Get {
                id: get

                x: root.wide ? 24 : parent.width - width - 20
                y: parent.height - height - 22
                big: root.wide
                ui: root.ui
                ident: root.hero?.id ?? ""
            }
        }

        Repeater {
            model: root.model.rows

            Column {
                id: shelf

                required property var modelData
                readonly property bool more: root.model.kinds.some(k => k.id === modelData.id)

                width: all.width
                spacing: 8

                Item {
                    width: parent.width
                    height: 32

                    Dots.Digits {
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - every.width - 12
                        elide: Text.ElideRight
                        ui: root.ui
                        size: 22
                        text: shelf.modelData.title
                        Accessible.role: Accessible.Heading
                    }

                    Parts.Tag {
                        id: every

                        visible: shelf.more
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        ui: root.ui
                        text: root.model.tr("All")
                        Accessible.name: `${text}: ${shelf.modelData.title}`
                        onClicked: root.model.visit("kind", shelf.modelData.id)
                    }
                }

                Rectangle {
                    width: parent.width
                    height: 1
                    color: root.ui.line
                }

                Grid {
                    id: grid

                    columns: Math.max(1, Math.min(3, Math.floor(shelf.width / 380)))
                    columnSpacing: 8

                    Repeater {
                        model: shelf.modelData.ids.slice(0, grid.columns === 1 ? 4 : 6)

                        Line {
                            required property string modelData

                            width: Math.floor((shelf.width + 8) / grid.columns) - 8
                            ui: root.ui
                            ident: modelData
                            onClicked: root.model.visit("app", ident)
                        }
                    }
                }
            }
        }
    }

    Column {
        parent: root
        visible: root.model.homeText !== ""
        anchors.centerIn: parent
        spacing: 12

        Dots.Digits {
            anchors.horizontalCenter: parent.horizontalCenter
            visible: root.model.homeWaits
            ui: root.ui
            color: root.ui.dim
            text: "..."
        }

        Dots.Words {
            ui: root.ui
            size: 14
            color: root.ui.dim
            text: root.model.homeText
        }
    }
}
