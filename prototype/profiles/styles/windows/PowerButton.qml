// SPDX-License-Identifier: GPL-3.0-only
// Adapted from end-4/dots-hyprland (GPL-3.0)
import QtQuick
import QtQuick.Controls

WSessionScreenTextButton {
    id: root

    property var services: Looks.services
    readonly property bool menuOpen: powerMenu.visible

    function closeMenu(): void {
        powerMenu.close();
    }
    readonly property var tr: text => root.services?.i18n ? root.services.i18n.tr(text) : text

    implicitWidth: 40
    implicitHeight: 40
    focusRingRadius: Looks.radius.large
    colBackground: ColorUtils.transparentize(Looks.darkColors.bg2)
    colBackgroundHover: Looks.applyContentTransparency(Looks.darkColors.bg2Hover)
    colBackgroundActive: Looks.applyContentTransparency(Looks.darkColors.bg2Active)
    color: root.down ? root.colBackgroundActive : root.hovered ? root.colBackgroundHover : root.colBackground

    background: Rectangle {
        radius: Looks.radius.medium
        color: root.color
    }

    contentItem: Item {
        FluentIcon {
            anchors.centerIn: parent
            implicitSize: 20
            genuine: true
            icon: "power"
            color: root.fgColor
        }
    }

    onClicked: {
        powerMenu.visible = !powerMenu.visible;
    }

    Action {
        id: sleepAction

        icon.name: "sleep"
        text: root.tr("Sleep")
        onTriggered: root.services?.session?.suspend()
    }

    Action {
        id: hibernateAction

        icon.name: "hibernate"
        text: root.tr("Hibernate")
        onTriggered: root.services?.session?.hibernate()
    }

    WMenu {
        id: powerMenu

        focus: true
        x: -powerMenu.implicitWidth / 2 + root.implicitWidth / 2
        y: -powerMenu.implicitHeight
        color: Looks.darkColors.bg1Base
        Component.onCompleted: {
            powerMenu.backgroundPane.borderColor = Looks.applyContentTransparency(Looks.darkColors.bg2Border);
            // Only what this computer can do
            if (root.services?.session?.canHibernate)
                powerMenu.insertAction(0, hibernateAction);
            if (root.services?.session?.canSuspend)
                powerMenu.insertAction(0, sleepAction);
        }
        delegate: WMenuItem {
            genuineIcon: true
            colBackground: ColorUtils.transparentize(Looks.darkColors.bg1Base)
            colBackgroundHover: Looks.applyContentTransparency(Looks.darkColors.bg2Hover)
            colBackgroundActive: Looks.applyContentTransparency(Looks.darkColors.bg2Active)
            colForeground: Looks.darkColors.fg
        }

        Action {
            icon.name: "power"
            text: root.tr("Shut down")
            onTriggered: root.services?.session?.poweroff()
        }
        Action {
            icon.name: "arrow-counterclockwise"
            text: root.tr("Restart")
            onTriggered: root.services?.session?.reboot()
        }
    }
}
