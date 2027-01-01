// SPDX-License-Identifier: GPL-3.0-or-later
// From: ScreenCheck.qml, its window
import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.modules.look

// qmllint disable uncreatable-type
PanelWindow {
    // qmllint enable uncreatable-type
    id: window

    required property var check

    screen: Quickshell.screens.find(s => s.name === window.check.where) ?? Quickshell.screens[0]
    color: "transparent"
    implicitWidth: 400
    implicitHeight: body.height
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "muda-screen-check"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand

    LookCard {
        id: body

        width: parent.width
        title: window.check.question
        about: window.check.words
        focus: true
        Keys.onEscapePressed: window.check.dropped()
        KeyNavigation.right: keepButton
        KeyNavigation.left: backButton

        Item {
            width: 1
            height: 8
        }
        Row {
            spacing: 8

            LookButton {
                id: keepButton

                primary: !window.check.backFirst
                text: window.check.keepText
                KeyNavigation.right: backButton
                KeyNavigation.left: backButton
                onClicked: window.check.kept()
            }
            LookButton {
                id: backButton

                primary: window.check.backFirst
                text: window.check.backText
                KeyNavigation.right: keepButton
                KeyNavigation.left: keepButton
                onClicked: window.check.dropped()
            }
        }
    }
}
