// SPDX-License-Identifier: GPL-3.0-or-later
// New: made of shell/modules/look like ScreenCheck.qml beside it; low on the screen, so that the "Save?" of a program stays free
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import Caelestia.I18n
import qs.modules.look
import qs.services

// qmllint disable uncreatable-type
PanelWindow {
    // qmllint enable uncreatable-type
    id: root

    required property var apps

    screen: Quickshell.screens.find(s => s.name === Hypr.focusedMonitor?.name) ?? Quickshell.screens[0]
    color: "transparent"
    anchors.bottom: true
    margins.bottom: 24
    implicitWidth: card.implicitWidth
    implicitHeight: card.height
    exclusiveZone: 0
    WlrLayershell.namespace: "muda-still-open"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand
    onBackingWindowVisibleChanged: {
        if (root.backingWindowVisible)
            Leaving.drawn = true;
    }

    LeaveCard {
        id: card

        width: parent.width
        focus: true

        LookList {
            id: list

            visible: !Leaving.asksFirst
            width: parent.width
            height: Math.min(list.contentHeight, 5 * 56 + 4 * list.spacing)
            model: Leaving.programs

            delegate: LookChoice {
                id: row

                required property var modelData
                readonly property var known: root.apps.identity(row.modelData.kind)
                readonly property string about: row.modelData.command !== "" ? Tr.tr("Still running: %1").arg(row.modelData.command) : row.modelData.count > 1 ? Tr.tr("%1 windows").arg(row.modelData.count) : row.modelData.title

                width: list.width
                height: 56
                radius: Look.small
                color: row.hovered ? Look.cardHover : Look.card
                border.width: row.activeFocus ? 2 : 1
                border.color: row.activeFocus ? Look.fg : Look.line
                onClicked: Hypr.bringWindow(row.modelData.address)

                Image {
                    id: picture

                    x: 14
                    anchors.verticalCenter: parent.verticalCenter
                    width: 28
                    height: 28
                    sourceSize: Qt.size(56, 56)
                    source: row.known.iconPath || Quickshell.iconPath("application-x-executable", true)
                }
                Column {
                    x: 56
                    width: parent.width - x - 14
                    anchors.verticalCenter: parent.verticalCenter

                    LookText {
                        width: parent.width
                        text: row.known.name || row.modelData.title
                        elide: Text.ElideRight
                        maximumLineCount: 1
                    }
                    LookText {
                        visible: text !== ""
                        width: parent.width
                        soft: true
                        text: row.about
                        font.pixelSize: Look.subText
                        elide: Text.ElideRight
                        maximumLineCount: 1
                    }
                }
            }
        }
    }
}
