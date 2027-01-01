// SPDX-License-Identifier: GPL-3.0-or-later
// The far corner of the taskbar: a thin line under the pointer, a click shows the desktop
import QtQuick
import "../../../styles/windows"
import "../menu.js" as Menu

BarButton {
    id: root

    implicitWidth: 12
    horizontalPadding: 0
    plate: false
    hoverTimer.interval: 600
    press: () => root.services.wm.showDesktop()
    tip: root.services.i18n.tr("Show desktop")
    rows: Menu.items("corner", root.services, "", null)

    contentItem: Item {
        Rectangle {
            anchors.centerIn: parent
            width: 1
            height: 16
            color: root.subfg
            opacity: root.hovered ? 1 : 0

            Behavior on opacity {
                Fade {}
            }
        }
    }
}
