// SPDX-License-Identifier: GPL-3.0-or-later
// The far corner of the taskbar: a thin line under the pointer, a click shows the desktop
import QtQuick
import Quickshell
import "../../../styles/windows"
import "../menu.js" as Menu

MouseArea {
    id: root

    required property var bar
    readonly property var services: root.bar.services
    readonly property bool barAtBottom: root.bar.barAtBottom
    property bool tip: false

    implicitWidth: 12
    hoverEnabled: true
    acceptedButtons: Qt.LeftButton | Qt.RightButton
    onPressed: {
        if (OpenPopup.current && !OpenPopup.current.holds(root))
            OpenPopup.current.close();
    }
    onClicked: event => {
        if (event.button === Qt.RightButton)
            menu.toggle();
        else
            root.services.wm.showDesktop();
    }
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
        // qmllint disable missing-property
        color: (root.QsWindow.window?.dark ?? Looks.dark) ? Looks.darkColors.subfg : Looks.lightColors.subfg
        // qmllint enable missing-property
        opacity: root.containsMouse ? 1 : 0

        Behavior on opacity {
            animation: Looks.transition.opacity.createObject(this)
        }
    }

    BarMenu {
        id: menu

        anchorItem: root
        barAtBottom: root.barAtBottom
        model: Menu.items("corner", root.services, "", null)
    }

    BarToolTip {
        barAtBottom: root.barAtBottom
        extraVisibleCondition: root.tip && root.containsMouse && !menu.active
        text: root.services.i18n.tr("Show desktop")
    }
}
