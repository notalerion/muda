// SPDX-License-Identifier: GPL-3.0-or-later
// New: the card of shell/modules/whatsnew/WhatsNewHost.qml with a switch in it; that one goes by itself and counts as seen, this one must not.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import Caelestia.I18n
import qs.modules.look
import qs.modules.nexus

LazyLoader {
    id: root

    required property var diag

    active: Boolean(root.diag?.telling && root.diag.aloneKnown)

    // qmllint disable uncreatable-type
    PanelWindow {
        // qmllint enable uncreatable-type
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
        WlrLayershell.namespace: "muda-reports"
        WlrLayershell.layer: WlrLayer.Top
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

        Timer {
            interval: 120000
            running: !over.hovered
            onTriggered: root.diag.telling = false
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
                    width: parent.width
                    text: root.diag?.agreed(Tr.tr("Help to repair Muda")) ?? ""
                    font.family: Look.titleFont
                    font.pixelSize: Look.nothing ? 26 : 20
                    font.weight: Look.nothing ? Font.Black : Font.DemiBold
                }
                LookRow {
                    width: parent.width
                    toggle: true
                    title: root.diag?.aloneTitle ?? ""
                    chosen: root.diag?.sendsAlone ?? false
                    onClicked: root.diag.setSendsAlone(!root.diag.sendsAlone)
                }
                LookText {
                    width: parent.width
                    soft: true
                    text: `${root.diag?.aloneText ?? ""} ${root.diag?.agreed(Tr.tr("What was sent is in Settings, Privacy, Diagnostics.")) ?? ""}`
                }
                LookText {
                    width: parent.width
                    visible: Boolean(root.diag?.aloneLost)
                    text: root.diag?.message ?? ""
                }
                LookButton {
                    anchors.right: parent.right
                    text: Tr.tr("OK")
                    onClicked: root.diag.heardAlone()
                }
            }
        }
    }
}
