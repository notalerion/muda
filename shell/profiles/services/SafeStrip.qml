// SPDX-License-Identifier: GPL-3.0-or-later
// New: NewScreen.qml and shell/modules/look are the pieces; the trays of the three styles hide what they hold, a notification goes away
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import Caelestia.I18n
import qs.services
import qs.modules.look

Variants {
    id: strips

    required property string level
    required property var shortcuts

    model: Quickshell.screens

    // qmllint disable uncreatable-type
    PanelWindow {
        // qmllint enable uncreatable-type
        id: root

        required property ShellScreen modelData
        readonly property string closeKey: strips.shortcuts.list.find(e => e.text === "Close the window" && e.key !== "")?.keys.join(" + ") ?? ""
        readonly property string about: strips.level === "1" ? Tr.tr("Safe mode: the buttons in title bars and your own modules and styles are off") : Tr.tr("Safe mode: the default style, without modules")
        property bool trying: false

        screen: root.modelData
        visible: !Hypr.hasFullscreenWindow(Hypr.monitorFor(root.modelData))
        color: Look.bg
        implicitHeight: 36
        exclusiveZone: implicitHeight
        WlrLayershell.namespace: "muda-safe-strip"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

        Component.onCompleted: strips.shortcuts.refresh()

        anchors {
            top: true
            left: true
            right: true
        }

        Row {
            anchors.centerIn: parent
            spacing: 12

            LookText {
                anchors.verticalCenter: parent.verticalCenter
                width: Math.min(implicitWidth, root.width - again.width - 44)
                elide: Text.ElideRight
                wrapMode: Text.NoWrap
                text: [root.about, root.closeKey !== "" ? Tr.tr("%1 closes a window").arg(root.closeKey) : ""].filter(Boolean).join(" · ")
            }
            LookButton {
                id: again

                implicitHeight: 28
                enabled: !root.trying
                text: root.trying ? Tr.tr("Starting") : Tr.tr("Try again")
                onClicked: {
                    root.trying = true;
                    Quickshell.execDetached([`${Quickshell.env("MUDA_RELEASE")}/bin/muda`, "shell", "retry"]);
                }
            }
        }
    }
}
