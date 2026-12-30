// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Caelestia
import Caelestia.I18n
import qs.modules.look
import qs.modules.nexus

// The window of the phone and of sending to near devices; nothing of it is loaded while it is closed
Scope {
    id: root

    readonly property var near: SettingsKit.services?.near ?? null

    LazyLoader {
        active: (root.near?.window ?? "") !== ""

        FloatingWindow {
            id: window

            readonly property bool sends: root.near?.window === "send"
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
                    root.near.close();
            }
            Component.onDestruction: Qt.callLater(() => CUtils.trimHeap())

            Item {
                anchors.fill: parent
                focus: true
                Keys.onEscapePressed: root.near.close()

                Loader {
                    anchors.fill: parent
                    active: window.sends
                    sourceComponent: SendView {
                        near: root.near
                    }
                }
                Loader {
                    anchors.fill: parent
                    active: !window.sends
                    sourceComponent: PhoneView {
                        near: root.near
                    }
                }
                LookButton {
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 6
                    plain: true
                    icon: "close"
                    Accessible.name: Tr.tr("Close")
                    onClicked: root.near.close()
                }
            }
        }
    }
}
