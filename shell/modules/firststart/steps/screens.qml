// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import Caelestia.I18n
import qs.modules.firststart
import qs.modules.look

Flickable {
    id: page

    required property FirstStart start
    readonly property var displays: page.start.all.displays

    contentHeight: rows.height
    clip: true

    Column {
        id: rows

        width: page.width
        spacing: 8

        LookRow {
            visible: page.displays.asking
            width: parent.width
            title: Tr.tr("Can you read this?")
            sub: Tr.tr("Back to before in %1 seconds").arg(page.displays.left)

            LookButton {
                primary: true
                text: Tr.tr("Keep")
                onClicked: page.displays.keep()
            }
            LookButton {
                text: Tr.tr("Back")
                onClicked: page.displays.revert()
            }
        }
        Repeater {
            model: page.displays.list

            Rectangle {
                id: screen

                required property var modelData
                readonly property bool main: page.displays.main === screen.modelData.name

                width: parent.width
                height: 104
                radius: Look.small
                color: Look.card
                border.width: 1
                border.color: Look.line

                LookText {
                    x: 16
                    y: 10
                    text: screen.modelData.model || screen.modelData.name
                }
                LookText {
                    x: 16
                    y: 30
                    soft: true
                    font.pixelSize: 12
                    text: `${screen.modelData.width} × ${screen.modelData.height}, ${Math.round(screen.modelData.rate)} Hz`
                }
                LookButton {
                    visible: page.displays.list.length > 1
                    anchors.right: parent.right
                    anchors.rightMargin: 12
                    y: 10
                    primary: screen.main
                    text: screen.main ? Tr.tr("Main screen") : Tr.tr("Make it the main one")
                    onClicked: page.displays.setMain(screen.modelData.name)
                }
                Row {
                    x: 16
                    y: 60
                    spacing: 6

                    Repeater {
                        model: page.displays.scales(screen.modelData)

                        LookButton {
                            required property var modelData

                            implicitWidth: 64
                            primary: Math.abs(modelData.value - screen.modelData.scale) < 0.005
                            text: modelData.text
                            onClicked: page.displays.pick(screen.modelData, "scale", modelData.value, screen.modelData.name)
                        }
                    }
                }
            }
        }
        LookText {
            visible: ways.visible
            topPadding: 8
            text: Tr.tr("Desktops with several screens")
        }
        Loader {
            id: ways

            readonly property var kit: Look.kit ?? ({ fg: Look.fg, subfg: Look.subfg, accent: Look.accent, cardRadius: Look.small, cardHover: Look.cardHover, cardBorderColor: Look.fieldLine, fontFamily: Look.font, tr: text => Tr.tr(text) })

            visible: page.displays.list.length > 1
            active: visible
            width: parent.width
            Component.onCompleted: setSource(`file://${page.start.styles.resolveShippedRoot()}/styles/windows/settings/pages/DesktopWays.qml`, { kit: ways.kit })
            onLoaded: item.picked.connect(value => page.start.all.multitasking.set("desktops", value))

            Binding {
                target: ways.item
                property: "kit"
                value: ways.kit
            }
            Binding {
                target: ways.item
                property: "value"
                value: page.start.all.multitasking.get("desktops")
            }
        }
    }
}
