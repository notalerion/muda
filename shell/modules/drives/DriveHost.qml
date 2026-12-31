// SPDX-License-Identifier: GPL-3.0-or-later
// New: the password of an encrypted drive, made of shell/modules/look; the window of polkit is bound to polkit's own questions.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import Caelestia.I18n
import qs.modules.look
import qs.modules.nexus

Scope {
    id: root

    readonly property var service: SettingsKit.services?.devices ?? null

    LazyLoader {
        active: Boolean(root.service?.asked)

        // qmllint disable uncreatable-type
        PanelWindow {
            // qmllint enable uncreatable-type
            id: window

            screen: Quickshell.screens.find(s => s.name === SettingsKit.services?.displays?.main) ?? Quickshell.screens[0]
            implicitWidth: 400
            implicitHeight: card.height
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.namespace: "muda-drive-password"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand

            Rectangle {
                id: card

                width: parent.width
                height: column.height + 48
                radius: Look.windows ? 8 : 24
                color: Look.bg
                border.width: 1
                border.color: Look.fieldLine
                Keys.onEscapePressed: root.service.dismiss()

                Column {
                    id: column

                    x: 24
                    y: 24
                    width: parent.width - 48
                    spacing: 16

                    LookText {
                        width: parent.width
                        text: root.service?.asked?.name ?? ""
                        textFormat: Text.PlainText
                        font.family: Look.titleFont
                        font.pixelSize: Look.nothing ? 26 : 20
                        font.weight: Look.nothing ? Font.Black : Font.DemiBold
                    }
                    LookText {
                        width: parent.width
                        soft: true
                        text: Tr.tr("This drive is encrypted. Type its password to open it.")
                    }
                    LookField {
                        id: field

                        width: parent.width
                        secret: true
                        icon: "lock"
                        hint: Tr.tr("Password")
                        enabled: !root.service?.unlocking
                        onAccepted: root.service.unlock(field.text)
                        Component.onCompleted: field.input.forceActiveFocus()
                    }
                    LookText {
                        width: parent.width
                        visible: text !== ""
                        text: root.service?.unlocking ? Tr.tr("Opening it...") : root.service?.refused ?? ""
                    }
                    Row {
                        anchors.right: parent.right
                        spacing: 8

                        LookButton {
                            text: Tr.tr("Cancel")
                            onClicked: root.service.dismiss()
                        }
                        LookButton {
                            primary: true
                            text: Tr.tr("Open")
                            enabled: field.text !== "" && !root.service?.unlocking
                            onClicked: root.service.unlock(field.text)
                        }
                    }
                }
            }

            Connections {
                target: root.service

                function onRefusedChanged(): void {
                    if (root.service.refused === "")
                        return;
                    field.text = "";
                    field.input.forceActiveFocus();
                }
            }
        }
    }
}
