// Adapted from end-4/dots-hyprland (waffle/actionCenter/mainPage/MainPageFooter.qml), GPL-3.0-only.
pragma ComponentBehavior: Bound

import QtQuick
import "../../../styles/windows"

FooterRectangle {
    id: root

    required property var services
    required property var bus
    property string screenName: ""

    readonly property bool hasBattery: Boolean(root.services?.power?.hasBattery ?? false)
    function tr(text: string): string {
        return root.services?.i18n ? root.services.i18n.tr(text) : text;
    }

    // Only a laptop has something on the left
    WBorderlessButton {
        visible: root.hasBattery
        anchors {
            verticalCenter: parent.verticalCenter
            left: parent.left
            leftMargin: 19
        }

        onClicked: {
            if (root.bus)
                root.bus.close("quickSettings", root.screenName);
            if (typeof root.services?.session?.openSettings === "function")
                root.services.session.openSettings("power");
        }

        contentItem: Row {
            spacing: 5

            Text {
                anchors.verticalCenter: parent.verticalCenter
                visible: text !== ""
                text: Glyphs.battery(Number(root.services?.power?.batteryPercent ?? 0), Boolean(root.services?.power?.charging), String(root.services?.power?.profile) === "power-saver")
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
                    const charge = root.services?.battery;
                    const percent = `${Math.round(Number(root.services?.power?.batteryPercent ?? 0))}%`;
                    if (!charge?.limited)
                        return percent;
                    return `${percent} · ${charge.resting ? root.tr("Plugged in, not charging") : charge.limit > 0 ? root.tr("Limited to %1%").arg(charge.limit) : root.tr("Limited")}`;
                }
            }
        }
    }

    WBorderlessButton {
        visible: typeof root.services?.session?.openSettings === "function"
        anchors {
            verticalCenter: parent.verticalCenter
            right: parent.right
            rightMargin: 18
        }

        onClicked: {
            if (root.bus)
                root.bus.close("quickSettings", root.screenName);
            if (typeof root.services?.session?.openSettings === "function")
                root.services.session.openSettings("");
        }

        contentItem: FluentIcon {
            genuine: true
            icon: "settings"
            implicitSize: 16
        }
    }
}
