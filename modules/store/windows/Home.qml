// SPDX-License-Identifier: GPL-3.0-or-later
// Home of the Store: large pictures that slide over, the open one wide and the next ones narrow, then the rows
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls.Basic
import "kit" as Kit
import "parts" as Parts

Flickable {
    id: root

    property var ui: null
    readonly property var model: ui.model
    readonly property int gap: 12
    readonly property int side: width >= 700 ? 28 : 16
    readonly property int columns: Math.max(1, Math.floor((width - 2 * side + gap) / (270 + gap)))
    readonly property real cell: (width - 2 * side - (columns - 1) * gap) / columns

    contentHeight: all.height + 32
    boundsBehavior: Flickable.StopAtBounds
    ScrollBar.vertical: Kit.Bar {
        ui: root.ui
    }

    Column {
        id: all

        width: parent.width
        spacing: 18
        topPadding: stage.visible ? 0 : 20

        Item {
            id: stage

            property int at: 0
            readonly property int amount: root.model.heroes.length
            readonly property real narrow: root.width < 700 || amount < 2 ? 0 : Math.max(150, (root.width - 2 * root.side) * 0.21)
            readonly property real wide: root.width - 2 * root.side - (narrow ? Math.min(2, amount - 1) * (narrow + root.gap) : 0)

            visible: amount > 0
            width: parent.width
            height: slides.tall + 32

            Repeater {
                id: slides

                readonly property int tall: Math.round(Math.min(350, Math.max(230, root.width * 0.32)))

                model: root.model.heroes

                Item {
                    id: slide

                    required property var modelData
                    required property int index
                    // Place after the open one; the round starts again at the end
                    readonly property int place: (index - stage.at + stage.amount) % Math.max(1, stage.amount)
                    readonly property bool open: place === 0
                    readonly property var card: root.model.appById[modelData.id] ?? null

                    function use(): void {
                        if (open)
                            root.model.visit("app", modelData.id);
                        else
                            stage.at = index;
                    }

                    visible: open || place < 3 && stage.narrow > 0
                    x: root.side + (open ? 0 : stage.wide + root.gap + (place - 1) * (stage.narrow + root.gap))
                    y: 4
                    width: open ? stage.wide : stage.narrow
                    height: slides.tall
                    activeFocusOnTab: visible
                    Accessible.role: Accessible.Button
                    Accessible.name: card ? `${card.name}, ${modelData.line}` : ""
                    Accessible.onPressAction: use()
                    Keys.onReturnPressed: use()
                    Keys.onEnterPressed: use()
                    Keys.onSpacePressed: use()

                    Behavior on x {
                        NumberAnimation {
                            duration: root.ui.time(333)
                            easing.type: Easing.OutCubic
                        }
                    }
                    Behavior on width {
                        NumberAnimation {
                            duration: root.ui.time(333)
                            easing.type: Easing.OutCubic
                        }
                    }

                    Shot {
                        id: art

                        anchors.fill: parent
                        radius: 8
                        ui: root.ui
                        app: slide.modelData.picture?.key ?? slide.modelData.id
                        index: slide.modelData.picture?.index ?? 0
                        size: "large"

                        // Words stay readable on any picture
                        Rectangle {
                            anchors.fill: parent
                            gradient: Gradient {
                                orientation: Gradient.Horizontal

                                GradientStop {
                                    position: 0
                                    color: "#c8000000"
                                }
                                GradientStop {
                                    position: slide.open ? 0.75 : 1
                                    color: slide.open ? "#18000000" : "#70000000"
                                }
                            }
                        }

                        AppIcon {
                            visible: slide.open && !art.there && parent.width > 520
                            x: parent.width - width - 56
                            anchors.verticalCenter: parent.verticalCenter
                            ui: root.ui
                            size: Math.round(slides.tall * 0.5)
                            source: slide.card?.icon ?? ""
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: slide.use()
                    }

                    Column {
                        x: slide.open ? 28 : 20
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 24
                        width: slide.open ? Math.min(400, slide.width - 56) : slide.width - 32
                        spacing: 8

                        AppIcon {
                            visible: !slide.open || art.there
                            ui: root.ui
                            size: slide.open ? 56 : 48
                            source: slide.card?.icon ?? ""
                        }

                        Kit.Words {
                            width: parent.width
                            ui: root.ui
                            size: slide.open ? 28 : 16
                            strong: true
                            color: "#ffffff"
                            text: slide.card?.name ?? ""
                        }

                        Kit.Words {
                            width: parent.width
                            ui: root.ui
                            size: slide.open ? 14 : 12
                            wrapMode: Text.Wrap
                            maximumLineCount: 2
                            color: "#e6ffffff"
                            text: slide.modelData.line || (slide.card?.summary ?? "")
                        }

                        Item {
                            width: 1
                            height: 4
                        }

                        Rectangle {
                            width: details.implicitWidth + 28
                            height: 32
                            radius: 4
                            color: "#33ffffff"
                            border.color: "#40ffffff"

                            Kit.Words {
                                id: details

                                anchors.centerIn: parent
                                ui: root.ui
                                size: 14
                                color: "#ffffff"
                                text: root.model.tr("See details")
                            }
                        }
                    }

                    Rectangle {
                        visible: slide.activeFocus
                        anchors.fill: parent
                        anchors.margins: -3
                        radius: 10
                        color: "transparent"
                        border.width: 2
                        border.color: root.ui.text
                    }
                }
            }

            // Which one is open
            Row {
                visible: stage.amount > 1
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom

                Repeater {
                    model: stage.amount

                    Item {
                        id: dot

                        required property int index

                        width: 16
                        height: 24

                        Rectangle {
                            anchors.centerIn: parent
                            width: stage.at === dot.index ? 7 : 5
                            height: width
                            radius: width / 2
                            color: root.ui.dim
                        }

                        MouseArea {
                            anchors.fill: parent
                            onClicked: stage.at = dot.index
                        }
                    }
                }
            }
        }

        Repeater {
            model: root.model.rows

            Column {
                id: shelf

                required property var modelData
                readonly property var every: modelData.ids
                readonly property int page: root.columns === 1 ? 3 : 2 * root.columns
                property int from: 0
                // Whole lines only; the last page goes back so far that it is full too
                readonly property var ids: {
                    const full = Math.floor(every.length / root.columns) * root.columns, amount = Math.min(page, full || every.length);
                    return every.slice(Math.min(from, every.length - amount), Math.min(from, every.length - amount) + amount);
                }

                onPageChanged: from = 0

                function turn(by: int): void {
                    shelf.from = Math.max(0, Math.min(shelf.every.length - shelf.ids.length, shelf.from + by * shelf.ids.length));
                }

                x: root.side
                width: root.width - 2 * root.side
                spacing: 12

                Item {
                    id: head

                    function use(): void {
                        root.model.visit("kind", shelf.modelData.id);
                    }

                    width: title.implicitWidth + 26
                    height: 28
                    activeFocusOnTab: true
                    Accessible.role: Accessible.Link
                    Accessible.name: shelf.modelData.title
                    Accessible.onPressAction: use()
                    Keys.onReturnPressed: use()
                    Keys.onEnterPressed: use()

                    Rectangle {
                        visible: head.activeFocus
                        anchors.fill: parent
                        anchors.leftMargin: -6
                        radius: 4
                        color: "transparent"
                        border.width: 2
                        border.color: root.ui.text
                    }

                    Kit.Words {
                        id: title

                        anchors.verticalCenter: parent.verticalCenter
                        ui: root.ui
                        size: 20
                        strong: true
                        text: shelf.modelData.title
                    }

                    Glyph {
                        x: title.implicitWidth + 8
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.verticalCenterOffset: 1
                        ui: root.ui
                        size: 12
                        name: "chevron-right"
                        color: root.ui.accentColor
                    }

                    MouseArea {
                        anchors.fill: parent
                        onClicked: head.use()
                    }

                    component Turn: Parts.PushButton {
                        parent: head
                        visible: shelf.every.length > shelf.ids.length
                        width: 28
                        height: 28
                        radius: 14
                        ui: root.ui
                        bare: true
                        glyph: "chevron-right"
                        glyphSize: 10
                    }

                    Turn {
                        x: shelf.width - 62
                        enabled: shelf.from > 0
                        rotation: 180
                        text: root.model.tr("Back")
                        onClicked: shelf.turn(-1)
                    }

                    Turn {
                        x: shelf.width - 28
                        enabled: shelf.from + shelf.ids.length < shelf.every.length
                        text: root.model.tr("More")
                        onClicked: shelf.turn(1)
                    }
                }

                Grid {
                    columns: root.columns
                    spacing: root.gap

                    Repeater {
                        model: shelf.ids

                        Card {
                            required property string modelData

                            width: root.cell
                            ui: root.ui
                            app: modelData
                        }
                    }
                }
            }
        }
    }
}
