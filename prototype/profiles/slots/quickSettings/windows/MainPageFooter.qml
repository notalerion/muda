// Adapted from end-4/dots-hyprland (waffle/actionCenter/mainPage/MainPageFooter.qml), GPL-3.0-only.
pragma ComponentBehavior: Bound

import QtQuick
import "../../../styles/windows"

FooterRectangle {
    id: root

    readonly property var power: Looks.services?.power ?? null


    signal settingsRequested(page: string)

    // Only a laptop has something on the left
    WBorderlessButton {
        visible: Boolean(root.power?.hasBattery)
        anchors {
            verticalCenter: parent.verticalCenter
            left: parent.left
            leftMargin: 19
        }

        onClicked: root.settingsRequested("power")

        contentItem: Row {
            spacing: 5

            Text {
                anchors.verticalCenter: parent.verticalCenter
                visible: text !== ""
                text: Glyphs.battery(root.power?.batteryPercent ?? 0, Boolean(root.power?.charging), root.power?.profile === "power-saver")
                color: Looks.colors.fg
                renderType: Text.NativeRendering
                font.family: Glyphs.family
                font.pixelSize: 16
            }

            FluentIcon {
                anchors.verticalCenter: parent.verticalCenter
                visible: Glyphs.family === ""
                icon: WIcons.batteryLevelIcon
                implicitSize: 20

                FluentIcon {
                    anchors.fill: parent
                    implicitSize: 20
                    icon: WIcons.batteryIcon
                }
            }

            WText {
                anchors.verticalCenter: parent.verticalCenter
                text: {
                    const charge = Looks.services?.battery;
                    const percent = `${Math.round(root.power?.batteryPercent ?? 0)}%`;
                    if (!charge?.limited)
                        return percent;
                    return `${percent} · ${charge.resting ? Looks.tr("Plugged in, not charging") : charge.limit > 0 ? Looks.tr("Limited to %1%").arg(charge.limit) : Looks.tr("Limited")}`;
                }
            }
        }
    }

    WBorderlessButton {
        anchors {
            verticalCenter: parent.verticalCenter
            right: parent.right
            rightMargin: 18
        }

        onClicked: root.settingsRequested("")

        contentItem: FluentIcon {
            genuine: true
            icon: "settings"
            implicitSize: 16
        }
    }
}
