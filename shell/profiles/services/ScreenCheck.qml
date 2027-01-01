// SPDX-License-Identifier: GPL-3.0-or-later
// New: made of shell/modules/look like NewScreen.qml beside it, which asks on the main screen; this asks "Keep?" on the screen it is about
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import Caelestia.I18n
import Caelestia.Services
import qs.modules.look
import qs.utils

Scope {
    id: root

    // Seconds left to answer; 0: no clock runs
    property alias left: count.left
    property string where: ""
    property string question: ""
    property string words: ""
    property string keepText: Tr.tr("Keep")
    property string backText: Tr.tr("Back")
    // The one that loses nothing stands out
    property bool backFirst: false

    signal kept()
    signal dropped()

    Countdown {
        id: count

        onOver: root.dropped()
    }

    Variants {
        model: root.where !== "" && !SessionManager.locked ? [Quickshell.screens.find(s => s.name === root.where) ?? Quickshell.screens[0]].filter(Boolean) : []

        // qmllint disable uncreatable-type
        PanelWindow {
            // qmllint enable uncreatable-type
            id: window

            required property ShellScreen modelData

            screen: window.modelData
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
                title: root.question
                about: root.words
                focus: true
                Keys.onEscapePressed: root.dropped()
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

                        primary: !root.backFirst
                        text: root.keepText
                        KeyNavigation.right: backButton
                        KeyNavigation.left: backButton
                        onClicked: root.kept()
                    }
                    LookButton {
                        id: backButton

                        primary: root.backFirst
                        text: root.backText
                        KeyNavigation.right: keepButton
                        KeyNavigation.left: keepButton
                        onClicked: root.dropped()
                    }
                }
            }
        }
    }
}
