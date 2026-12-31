// SPDX-License-Identifier: GPL-3.0-or-later
// New: made of shell/modules/look; shell/profiles/services/NewScreen.qml, the nearest card, asks a question and takes the keyboard.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import Caelestia.I18n
import qs.modules.look
import qs.modules.nexus

Scope {
    id: root

    readonly property var service: SettingsKit.services?.whatsNew ?? null

    LazyLoader {
        active: root.service?.open ?? false

        // qmllint disable uncreatable-type
        PanelWindow {
            // qmllint enable uncreatable-type
            id: window

            screen: Quickshell.screens.find(s => s.name === SettingsKit.services?.displays?.main) ?? Quickshell.screens[0]
            anchors {
                left: true
                bottom: true
            }
            margins {
                left: 16
                bottom: 16
            }
            implicitWidth: 400
            implicitHeight: card.height
            color: "transparent"
            WlrLayershell.namespace: "muda-whats-new"
            WlrLayershell.layer: root.service?.asked ? WlrLayer.Overlay : WlrLayer.Top
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

            Timer {
                interval: 60000
                running: !over.hovered
                onTriggered: root.service.close()
            }

            Rectangle {
                id: card

                width: parent.width
                height: column.height + 40
                radius: Look.windows ? 8 : 24
                color: Look.bg
                border.width: 1
                border.color: Look.fieldLine

                HoverHandler {
                    id: over
                }

                Column {
                    id: column

                    x: 20
                    y: 20
                    width: parent.width - 40
                    spacing: 16

                    LookText {
                        width: parent.width - 40
                        text: Tr.tr("What is new")
                        font.family: Look.titleFont
                        font.pixelSize: Look.nothing ? 26 : 20
                        font.weight: Look.nothing ? Font.Black : Font.DemiBold
                    }

                    Repeater {
                        model: root.service?.points ?? []

                        Item {
                            id: point

                            required property var modelData

                            width: column.width
                            height: words.height

                            LookIcon {
                                y: 2
                                name: point.modelData.icon ?? "auto_awesome"
                                color: Look.nothing ? Look.fg : Look.accent
                                size: 20
                            }
                            Column {
                                id: words

                                x: 36
                                width: parent.width - 36
                                spacing: 4

                                LookText {
                                    width: parent.width
                                    text: Tr.tr(point.modelData.title)
                                    font.weight: Font.DemiBold
                                }
                                LookText {
                                    width: parent.width
                                    visible: text !== ""
                                    soft: true
                                    text: Tr.tr(point.modelData.text ?? "")
                                }
                                Item {
                                    width: 1
                                    height: 4
                                }
                                LookButton {
                                    text: Tr.tr(point.modelData.button ?? "Open")
                                    onClicked: root.service.follow(point.modelData)
                                }
                            }
                        }
                    }
                }

                LookButton {
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 12
                    width: height
                    plain: true
                    icon: "close"
                    onClicked: root.service.close()
                }
            }
        }
    }
}
