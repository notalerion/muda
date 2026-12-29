// SPDX-License-Identifier: GPL-3.0-or-later
// The far corner of the taskbar: a thin line under the pointer, a click shows the desktop
import QtQuick
import "../../../styles/windows"

MouseArea {
    id: root

    required property var services
    property bool barAtBottom: true
    property bool tip: false

    implicitWidth: 12
    hoverEnabled: true
    onClicked: root.services.wm.showDesktop()
    onContainsMouseChanged: root.tip = false

    Timer {
        running: root.containsMouse
        interval: 600
        onTriggered: root.tip = true
    }

    Rectangle {
        anchors.centerIn: parent
        width: 1
        height: 16
        color: Looks.colors.subfg
        opacity: root.containsMouse ? 1 : 0

        Behavior on opacity {
            animation: Looks.transition.opacity.createObject(this)
        }
    }

    BarToolTip {
        barAtBottom: root.barAtBottom
        extraVisibleCondition: root.tip && root.containsMouse
        text: root.services.i18n.tr("Show desktop")
    }
}
