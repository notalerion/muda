// SPDX-License-Identifier: GPL-3.0-or-later
// From: StillOpen.qml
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

    screen: Quickshell.screens.find(s => s.name === Hypr.focusedMonitor?.name) ?? Quickshell.screens[0]
    color: "transparent"
    implicitWidth: 420
    implicitHeight: body.height
    exclusiveZone: 0
    WlrLayershell.namespace: "muda-later-count"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

    LookCard {
        id: body

        width: parent.width
        title: (Later.what === "sleep" ? Tr.tr("This computer sleeps in %1 s") : Tr.tr("This computer shuts down in %1 s")).arg(Later.count)
        about: Tr.tr("Press any key to stop it.")
        focus: true
        Accessible.role: Accessible.AlertMessage
        Accessible.name: `${body.title}, ${body.about}`
        Keys.onPressed: event => {
            event.accepted = true;
            Later.cancel();
        }

        Item {
            width: 1
            height: 8
        }
        LookButton {
            activeFocusOnTab: false
            primary: true
            text: Tr.tr("Stay on")
            onClicked: Later.cancel()
        }
    }
}
