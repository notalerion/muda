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

            function send(): void {
                const typed = field.text;
                field.clear();
                root.service.unlock(typed, root.service.asked);
            }

            LookCard {
                id: card

                width: parent.width
                padTop: 24
                spacing: 16
                title: root.service?.asked?.name ?? ""
                about: Tr.tr("This drive is encrypted. Type its password to open it.")
                Keys.onEscapePressed: root.service.dismiss()

                LookField {
                    id: field

                    width: parent.width
                    secret: true
                    icon: "lock"
                    hint: Tr.tr("Password")
                    enabled: !root.service?.unlocking
                    onAccepted: window.send()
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
                        onClicked: window.send()
                    }
                }
            }

            Connections {
                target: root.service

                function onAskedChanged(): void {
                    field.clear();
                }

                function onRefusedChanged(): void {
                    if (root.service.refused === "")
                        return;
                    field.clear();
                    field.input.forceActiveFocus();
                }
            }
        }
    }
}
