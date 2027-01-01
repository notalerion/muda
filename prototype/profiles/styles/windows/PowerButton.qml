// SPDX-License-Identifier: GPL-3.0-only
// Adapted from end-4/dots-hyprland (GPL-3.0)
import QtQuick
import QtQuick.Controls

WSessionScreenTextButton {
    id: root

    property var services: Looks.services
    readonly property bool menuOpen: powerMenu.visible

    signal chosen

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

    readonly property var signs: ({ suspend: "sleep", screenOff: "desktop", hibernate: "hibernate", poweroff: "power", reboot: "arrow-counterclockwise", rebootInto: "arrow-sync" })

    WMenu {
        id: powerMenu

        focus: true
        x: -powerMenu.implicitWidth / 2 + root.implicitWidth / 2
        y: -powerMenu.implicitHeight
        color: Looks.darkColors.bg1Base
        Component.onCompleted: powerMenu.backgroundPane.borderColor = Looks.applyContentTransparency(Looks.darkColors.bg2Border)
        delegate: WMenuItem {
            genuineIcon: true
            colBackground: ColorUtils.transparentize(Looks.darkColors.bg1Base)
            colBackgroundHover: Looks.applyContentTransparency(Looks.darkColors.bg2Hover)
            colBackgroundActive: Looks.applyContentTransparency(Looks.darkColors.bg2Active)
            colForeground: Looks.darkColors.fg
        }

        Instantiator {
            model: root.services?.session?.offers(["suspend", "screenOff", "hibernate", "poweroff", "reboot"]) ?? []
            delegate: Action {
                required property var modelData

                icon.name: root.signs[modelData.id]
                text: modelData.text
                onTriggered: {
                    root.chosen();
                    modelData.run();
                }
            }
            onObjectAdded: (index, action) => powerMenu.insertAction(index, action)
            onObjectRemoved: (index, action) => powerMenu.removeAction(action)
        }
    }
}
