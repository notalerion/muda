// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at shell/modules/drives/DriveHost.qml, whose card this is with rows in it
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import Caelestia.I18n
import qs.modules.look

LazyLoader {
    id: root

    required property var codes

    active: root.codes.found.length > 0

    // qmllint disable uncreatable-type
    PanelWindow {
        // qmllint enable uncreatable-type
        id: window

        property int copied: -1

        screen: Quickshell.screens.find(s => s.name === root.codes.screenName) ?? Quickshell.screens[0]
        implicitWidth: 440
        implicitHeight: card.height
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.namespace: "muda-codes"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand

        Connections {
            target: root.codes

            function onFoundChanged(): void {
                window.copied = -1;
            }
        }

        LookCard {
            id: card

            width: parent.width
            padTop: 24
            spacing: 16
            title: root.codes.found.length === 1 ? Tr.tr("This is in the picture") : Tr.tr("These are in the picture")
            focus: true
            Keys.onEscapePressed: root.codes.dismiss()

            Flickable {
                width: parent.width
                height: Math.min(contentHeight, (window.screen?.height ?? 720) * 0.6)
                contentHeight: list.height
                boundsBehavior: Flickable.StopAtBounds
                clip: true

                Column {
                    id: list

                    width: parent.width
                    spacing: 8

                    Repeater {
                        model: root.codes.found

                        Rectangle {
                            id: row

                            required property var modelData
                            required property int index
                            readonly property bool leads: row.modelData.kind === "link" || row.modelData.kind === "mail"
                            readonly property bool wifi: row.modelData.kind === "wifi"

                            width: list.width
                            height: words.height + 32
                            radius: Look.radius
                            color: Look.card
                            border.width: 1
                            border.color: Look.line

                            Column {
                                id: words

                                x: 16
                                y: 16
                                width: parent.width - 32
                                spacing: 8

                                LookText {
                                    width: parent.width
                                    visible: text !== ""
                                    text: row.leads ? row.modelData.host : row.wifi ? row.modelData.ssid : ""
                                    font.weight: Font.DemiBold
                                    wrapMode: Text.WrapAnywhere
                                }
                                LookText {
                                    width: parent.width
                                    soft: row.leads || row.wifi
                                    text: row.wifi ? root.codes.wifiWords(row.modelData) : row.modelData.text
                                    wrapMode: row.wifi ? Text.Wrap : Text.WrapAtWordBoundaryOrAnywhere
                                }
                                LookText {
                                    width: parent.width
                                    visible: row.modelData.cut === true
                                    soft: true
                                    text: Tr.tr("It goes on, this is the beginning")
                                }
                                Row {
                                    anchors.right: parent.right
                                    spacing: 8

                                    LookButton {
                                        visible: !row.wifi
                                        text: window.copied === row.index ? Tr.tr("Copied") : Tr.tr("Copy")
                                        onClicked: {
                                            root.codes.copy(row.modelData);
                                            window.copied = row.index;
                                        }
                                    }
                                    LookButton {
                                        visible: row.leads
                                        primary: true
                                        text: Tr.tr("Open")
                                        onClicked: root.codes.open(row.modelData)
                                    }
                                    LookButton {
                                        visible: row.wifi && row.modelData.usable
                                        primary: true
                                        enabled: row.wifi && root.codes.canJoin(row.modelData)
                                        text: Tr.tr("Connect")
                                        onClicked: root.codes.join(row.modelData)
                                    }
                                }
                            }
                        }
                    }
                }
            }

            LookButton {
                anchors.right: parent.right
                text: Tr.tr("Close")
                onClicked: root.codes.dismiss()
            }
        }
    }
}
