// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Caelestia.I18n
import qs.modules.look
import qs.modules.nexus

// The window of the phone and of sending to near devices
FloatingWindow {
    id: window

    readonly property var near: SettingsKit.services?.near ?? null
    readonly property bool sends: window.near?.window === "send"
    readonly property size fixed: window.sends ? Qt.size(560, 620) : Qt.size(940, 640)

    title: window.sends ? Tr.tr("Send nearby") : Look.windows ? Tr.tr("Phone Link") : Tr.tr("Phone")
    color: Look.windowBg
    implicitWidth: window.fixed.width
    implicitHeight: window.fixed.height
    // One size only: such a window floats
    minimumSize: window.fixed
    maximumSize: window.fixed
    onVisibleChanged: {
        if (!visible)
            window.near.close();
    }

    Item {
        anchors.fill: parent
        focus: true
        Keys.onEscapePressed: window.near.close()

        Loader {
            readonly property string wanted: window.sends ? "SendView.qml" : "PhoneView.qml"

            anchors.fill: parent
            onWantedChanged: setSource(wanted, { near: window.near })
        }
        LookClose {
            onClicked: window.near.close()
        }
    }
}
