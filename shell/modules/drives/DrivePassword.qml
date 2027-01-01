// SPDX-License-Identifier: GPL-3.0-or-later
// New: the password of an encrypted drive, made of shell/modules/look; the window of polkit is bound to polkit's own questions.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import Caelestia.I18n
import qs.modules.look
import qs.modules.nexus

// qmllint disable uncreatable-type
PanelWindow {
    // qmllint enable uncreatable-type
    id: window

    readonly property var service: SettingsKit.services?.devices ?? null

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
        window.service.unlock(typed, window.service.asked);
    }

    LookCard {
        id: card

        width: parent.width
        padTop: 24
        spacing: 16
        title: window.service?.asked?.name ?? ""
        about: Tr.tr("This drive is encrypted. Type its password to open it.")
        Keys.onEscapePressed: window.service.dismiss()

        LookField {
            id: field

            width: parent.width
            secret: true
            icon: "lock"
            hint: Tr.tr("Password")
            enabled: !window.service?.unlocking
            onAccepted: window.send()
            Component.onCompleted: field.input.forceActiveFocus()
        }
        LookText {
            width: parent.width
            visible: text !== ""
            text: window.service?.unlocking ? Tr.tr("Opening it...") : window.service?.refused ?? ""
        }
        Row {
            anchors.right: parent.right
            spacing: 8

            LookButton {
                text: Tr.tr("Cancel")
                onClicked: window.service.dismiss()
            }
            LookButton {
                primary: true
                text: Tr.tr("Open")
                enabled: field.text !== "" && !window.service?.unlocking
                onClicked: window.send()
            }
        }
    }

    Connections {
        target: window.service

        function onAskedChanged(): void {
            field.clear();
        }

        function onRefusedChanged(): void {
            if (window.service.refused === "")
                return;
            field.clear();
            field.input.forceActiveFocus();
        }
    }
}
