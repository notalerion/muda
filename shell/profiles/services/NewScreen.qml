// SPDX-License-Identifier: GPL-3.0-or-later
// "A new display": what to do with it, as small drawings of the screens. On the main screen.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import Caelestia.I18n
import Caelestia.Scheme
import qs.services

// qmllint disable uncreatable-type
PanelWindow {
    // qmllint enable uncreatable-type
    id: root

    required property var known
    // Name of the profile, "" for Caelestia's own look
    property string style: ""
    readonly property var question: root.known.question
    property bool always: true

    readonly property bool dark: Colours.mode !== ColoursImpl.Light
    readonly property bool win: root.style === "windows"
    readonly property bool dots: root.style === "nothing"
    readonly property color ground: root.win ? (root.dark ? "#2c2c2c" : "#f9f9f9") : root.dots ? (root.dark ? "#0e0e0e" : "#ffffff") : Colours.palette.surfaceContainer
    readonly property color low: root.win ? (root.dark ? "#202020" : "#eeeeee") : root.ground
    readonly property color line: root.win ? (root.dark ? "#3d3d3d" : "#d6d6d6") : root.dots ? (root.dark ? "#2a2a2a" : "#c8c8c8") : Colours.palette.outlineVariant
    readonly property color ink: root.win ? (root.dark ? "#ffffff" : "#1a1a1a") : root.dots ? (root.dark ? "#f2f2f2" : "#0b0b0b") : Colours.palette.onSurface
    readonly property color soft: root.win ? (root.dark ? "#c5c5c5" : "#5d5d5d") : root.dots ? (root.dark ? "#8c8c8c" : "#666666") : Colours.palette.onSurfaceVariant
    readonly property color accent: root.dots ? "#d71921" : Colours.palette.primary
    readonly property int corner: root.win ? 4 : root.dots ? 14 : 16
    readonly property string face: root.pickFont(root.win ? ["Segoe UI Variable Text", "Segoe UI Variable", "Segoe UI", "Selawik"] : root.dots ? ["Space Grotesk"] : ["Rubik"])
    readonly property string headFace: root.dots ? root.pickFont(["Doto", "Space Mono"]) : root.face

    // A projector is there to show the same; that one comes first
    readonly property var ways: {
        const all = [
            { mode: "extend", text: Tr.tr("Extend") },
            { mode: "duplicate", text: Tr.tr("Duplicate") },
            { mode: "second", text: Tr.tr("Only this one") }
        ];
        return root.question?.kind === "projector" ? [all[1], all[0], all[2]] : all;
    }

    function pickFont(names: var): string {
        const have = Qt.fontFamilies();
        return names.find(n => have.includes(n)) ?? "Noto Sans";
    }

    screen: Quickshell.screens.find(s => s.name === root.known.displays?.main) ?? Quickshell.screens[0]
    color: "transparent"
    implicitWidth: 460
    implicitHeight: body.height
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "muda-new-screen"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand

    component Words: Text {
        color: root.ink
        font.family: root.face
        font.pixelSize: 14
        textFormat: Text.PlainText
        elide: Text.ElideRight
    }

    Rectangle {
        id: body

        width: parent.width
        height: column.height + 1
        radius: root.win ? 8 : 24
        color: root.ground
        border.width: 1
        border.color: root.line
        focus: true
        Keys.onEscapePressed: root.known.dismiss()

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
                    font.family: root.headFace
                    font.pixelSize: 20
                    font.weight: Font.DemiBold
                }
                Words {
                    width: parent.width
                    color: root.soft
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
                            radius: root.corner
                            color: area.pressed ? Qt.alpha(root.ink, 0.04) : area.containsMouse ? Qt.alpha(root.ink, 0.1) : Qt.alpha(root.ink, 0.05)
                            border.width: way.activeFocus ? 2 : 1
                            border.color: way.activeFocus ? root.ink : root.line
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
                                        radius: root.win ? 3 : 6
                                        color: "transparent"
                                        border.width: 2
                                        border.color: drawn.lit ? root.ink : Qt.alpha(root.ink, 0.35)

                                        Rectangle {
                                            visible: drawn.lit
                                            // One picture over both, or the same on each
                                            x: way.mode === "extend" && drawn.index === 0 ? 14 : way.mode === "extend" ? 2 : 12
                                            y: 9
                                            width: way.mode === "extend" ? 32 : 24
                                            height: 13
                                            radius: 2
                                            color: root.accent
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
                    radius: root.win ? 4 : 6
                    color: root.always ? root.accent : "transparent"
                    border.width: root.always ? 0 : 1
                    border.color: root.soft

                    Words {
                        anchors.centerIn: parent
                        visible: root.always
                        text: "✓"
                        font.pixelSize: 13
                        color: root.dots ? "#ffffff" : Colours.palette.onPrimary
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
            color: root.soft

            MouseArea {
                anchors.fill: parent
                anchors.margins: -10
                onClicked: root.known.dismiss()
            }
        }
    }
}
