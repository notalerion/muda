// SPDX-License-Identifier: GPL-3.0-or-later
// "A new display": what to do with it, as small drawings of the screens. At the right edge of the main screen,
// under the panels, and without the keys until the pointer comes: what one is using stays open.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import Caelestia.I18n
import Caelestia.Scheme
import qs.services
import qs.modules.look

// qmllint disable uncreatable-type
PanelWindow {
    // qmllint enable uncreatable-type
    id: root

    required property var known
    readonly property var question: root.known.question
    property bool always: true
    property bool touched: false

    readonly property color ground: Look.own ? Colours.palette.surfaceContainer : Look.said("menu")
    readonly property color low: Look.windows ? Look.said("base") : root.ground
    readonly property color line: Look.own ? Colours.palette.outlineVariant : Look.fieldLine

    // A projector is there to show the same; that one comes first
    readonly property var ways: {
        const all = [
            { mode: "extend", text: Tr.tr("Extend") },
            { mode: "duplicate", text: Tr.tr("Duplicate") },
            { mode: "second", text: Tr.tr("Only this one") }
        ];
        return root.question?.kind === "projector" ? [all[1], all[0], all[2]] : all;
    }

    screen: Quickshell.screens.find(s => s.name === root.known.displays?.main) ?? Quickshell.screens[0]
    color: "transparent"
    implicitWidth: 460
    implicitHeight: body.height
    anchors.right: true
    margins.right: 12
    exclusiveZone: 0
    WlrLayershell.namespace: "muda-new-screen"
    WlrLayershell.layer: Hypr.hasFullscreenWindow(Hypr.monitorFor(root.screen)) ? WlrLayer.Overlay : WlrLayer.Top
    WlrLayershell.keyboardFocus: root.touched ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    component Words: Text {
        color: Look.fg
        font.family: Look.font
        font.pixelSize: 14
        textFormat: Text.PlainText
        elide: Text.ElideRight
    }

    Rectangle {
        id: body

        width: parent.width
        height: column.height + 1
        radius: Look.windows ? 8 : 24
        color: root.ground
        border.width: 1
        border.color: root.line
        focus: true
        Keys.onEscapePressed: root.known.dismiss()

        HoverHandler {
            onHoveredChanged: root.touched = root.touched || hovered
        }

        Column {
            id: column

            width: parent.width

            Column {
                x: 24
                width: parent.width - 48
                topPadding: 22
                bottomPadding: 20
                spacing: 4

                Words {
                    width: parent.width - 30
                    text: root.question?.name ?? ""
                    font.family: Look.titleFont
                    font.pixelSize: 20
                    font.weight: Font.DemiBold
                }
                Words {
                    width: parent.width
                    wrapMode: Text.Wrap
                    color: Look.subfg
                    text: root.question?.kind === "tv" ? Tr.tr("A new TV. How do you want to use it?") : root.question?.kind === "projector" ? Tr.tr("A new projector. How do you want to use it?") : Tr.tr("A new display. How do you want to use it?")
                }
                Item {
                    width: 1
                    height: 10
                }

                Row {
                    spacing: 10

                    Repeater {
                        model: root.ways

                        Rectangle {
                            id: way

                            required property var modelData
                            required property int index
                            readonly property string mode: way.modelData.mode

                            width: (column.width - 48 - 20) / 3
                            height: 116
                            radius: Look.small
                            color: area.pressed ? Qt.alpha(Look.fg, 0.04) : area.containsMouse ? Qt.alpha(Look.fg, 0.1) : Qt.alpha(Look.fg, 0.05)
                            border.width: way.activeFocus ? 2 : 1
                            border.color: way.activeFocus ? Look.fg : root.line
                            activeFocusOnTab: true
                            focus: way.index === 0
                            Keys.onReturnPressed: root.known.answer(way.mode, root.always)
                            Keys.onEnterPressed: root.known.answer(way.mode, root.always)
                            Keys.onSpacePressed: root.known.answer(way.mode, root.always)

                            // The two screens; filled: it shows something
                            Row {
                                anchors.horizontalCenter: parent.horizontalCenter
                                y: 26
                                spacing: 6

                                Repeater {
                                    model: 2

                                    Rectangle {
                                        id: drawn

                                        required property int index
                                        readonly property bool lit: way.mode !== "second" || drawn.index === 1

                                        width: 48
                                        height: 31
                                        radius: Look.windows ? 3 : 6
                                        color: "transparent"
                                        border.width: 2
                                        border.color: drawn.lit ? Look.fg : Qt.alpha(Look.fg, 0.35)

                                        Rectangle {
                                            visible: drawn.lit
                                            // One picture over both, or the same on each
                                            x: way.mode === "extend" && drawn.index === 0 ? 14 : way.mode === "extend" ? 2 : 12
                                            y: 9
                                            width: way.mode === "extend" ? 32 : 24
                                            height: 13
                                            radius: 2
                                            color: Look.accent
                                        }
                                    }
                                }
                            }

                            Words {
                                anchors.horizontalCenter: parent.horizontalCenter
                                y: 80
                                width: Math.min(implicitWidth, parent.width - 8)
                                text: way.modelData.text
                            }

                            MouseArea {
                                id: area

                                anchors.fill: parent
                                hoverEnabled: true
                                onClicked: root.known.answer(way.mode, root.always)
                            }
                        }
                    }
                }
            }

            Rectangle {
                width: parent.width - 2
                x: 1
                height: 56
                bottomLeftRadius: body.radius - 1
                bottomRightRadius: body.radius - 1
                color: root.low

                Rectangle {
                    id: box

                    x: 23
                    anchors.verticalCenter: parent.verticalCenter
                    width: 20
                    height: 20
                    radius: Look.windows ? 4 : 6
                    color: root.always ? Look.accent : "transparent"
                    border.width: box.activeFocus ? 2 : root.always ? 0 : 1
                    border.color: box.activeFocus ? Look.fg : Look.subfg
                    activeFocusOnTab: true
                    Keys.onSpacePressed: root.always = !root.always

                    Words {
                        anchors.centerIn: parent
                        visible: root.always
                        text: "✓"
                        font.pixelSize: 13
                        color: Look.accentFg
                    }
                }
                Words {
                    x: 53
                    width: parent.width - x - 20
                    anchors.verticalCenter: parent.verticalCenter
                    text: Tr.tr("Always do this with this display")
                }
                MouseArea {
                    anchors.fill: parent
                    onClicked: root.always = !root.always
                }
            }
        }

        // Closed: extended this time, asked again the next
        Words {
            anchors.right: parent.right
            anchors.rightMargin: 20
            y: 18
            text: "✕"
            color: Look.subfg

            MouseArea {
                anchors.fill: parent
                anchors.margins: -10
                onClicked: root.known.dismiss()
            }
        }
    }
}
