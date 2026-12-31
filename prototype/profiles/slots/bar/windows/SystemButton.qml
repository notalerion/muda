// SPDX-License-Identifier: GPL-3.0-or-later
// Adapted from end-4/dots-hyprland (modules/waffle/bar/SystemButton.qml), GPL-3.0.
pragma ComponentBehavior: Bound

import QtQuick
import "../../../styles/windows"
import "../menu.js" as Menu

BarButton {
    id: root

    required property var services
    required property var bus
    required property string screenName
    property bool barAtBottom: true
    property string openSlot: ""

    readonly property bool isEthernet: root.services.network.type === "ethernet"
    readonly property string networkLabel: !root.services.network.connected
        ? root.services.i18n.tr("Network")
        : root.isEthernet
        ? root.services.i18n.tr("Ethernet")
        : (root.services.network.ssid !== "" ? root.services.network.ssid : root.services.i18n.tr("Wi-Fi"))
    readonly property string volumeLabel: root.services.audio.muted
        ? root.services.i18n.tr("Muted")
        : `${Math.round(Number(root.services.audio.volume ?? 0) * 100)}%`

    readonly property string batteryLeft: {
        const minutes = Math.round(Number(root.services.power.secondsLeft ?? 0) / 60);
        if (root.services.power.charging)
            return ` (${root.services.i18n.tr("Charging")})`;
        return minutes > 0 ? ` · ${root.services.i18n.tr("%1 left").arg(root.services.power.shortTime(minutes))}` : "";
    }

    // Backup power: { on, shortText, leftText, urgent, ending, togglePanel }, null without a battery
    readonly property var reserve: root.services.power.reserve ?? null
    readonly property bool backup: Boolean(root.reserve?.on)
    readonly property color batteryColor: !root.backup ? root.fg : root.reserve.urgent || root.reserve.ending ? (root.dark ? "#ff99a4" : "#c42b1c") : root.dark ? "#ffb84d" : "#9d5d00"

    horizontalPadding: 4
    checked: root.openSlot === "quickSettings"
    onHoveredChanged: root.bus.emit("slot.soon", root.screenName, { slot: "quickSettings", soon: root.hovered })
    onClicked: root.bus.toggle("quickSettings", root.screenName)

    contentItem: Item {
        anchors.fill: parent
        implicitHeight: iconsRow.implicitHeight
        implicitWidth: iconsRow.implicitWidth

        Row {
            id: iconsRow

            anchors.centerIn: parent
            spacing: 0

            IconHoverArea {
                id: internetHoverArea

                iconItem: FluentIcon {
                    anchors.centerIn: parent
                    // The weak bars behind the strong ones belong to Wi-Fi only
                    icon: WIcons.internetIcon.startsWith("wifi") ? "wifi-1" : ""
                    implicitSize: 16
                    genuine: true
                    color: root.dark ? Looks.darkColors.inactiveIcon : Looks.lightColors.inactiveIcon

                    FluentIcon {
                        anchors.fill: parent
                        icon: WIcons.internetIcon
                        color: root.fg
                        implicitSize: 16
                        genuine: true
                    }
                }
            }

            IconHoverArea {
                id: volumeHoverArea

                iconItem: FluentIcon {
                    anchors.centerIn: parent
                    icon: "speaker"
                    implicitSize: 16
                    genuine: true
                    color: root.dark ? Looks.darkColors.inactiveIcon : Looks.lightColors.inactiveIcon

                    FluentIcon {
                        anchors.fill: parent
                        icon: WIcons.volumeIcon
                        color: root.fg
                        implicitSize: 16
                        genuine: true
                    }
                }

                onScrollUp: root.services.audio.setVolume(Number(root.services.audio.volume ?? 0) + 0.05)
                onScrollDown: root.services.audio.setVolume(Number(root.services.audio.volume ?? 0) - 0.05)
            }

            IconHoverArea {
                id: batteryHoverArea

                visible: Boolean(root.services.power.hasBattery)
                implicitWidth: root.backup ? 28 + leftText.implicitWidth : 24
                onPressed: event => event.accepted = root.backup && event.button === Qt.LeftButton
                onClicked: root.reserve.togglePanel(root.screenName, root.barAtBottom ? "bottom" : "top")
                onScrollUp: root.services.brightness.turn(root.screenName, 1)
                onScrollDown: root.services.brightness.turn(root.screenName, -1)
                iconItem: Item {
                    readonly property string glyph: Glyphs.battery(Number(root.services.power.batteryPercent ?? 0), Boolean(root.services.power.charging), root.services.power.saver || String(root.services.power.profile) === "power-saver")

                    anchors.verticalCenter: parent?.verticalCenter
                    x: 2
                    implicitWidth: 20
                    implicitHeight: 20

                    Text {
                        anchors.centerIn: parent
                        text: parent.glyph
                        color: root.batteryColor
                        renderType: Text.NativeRendering
                        font.family: Glyphs.family
                        font.pixelSize: 16
                    }

                    FluentIcon {
                        anchors.centerIn: parent
                        visible: batteryHoverArea.visible && parent.glyph === ""
                        icon: visible ? WIcons.batteryLevelIcon : ""
                        color: root.batteryColor
                        implicitSize: 19

                        FluentIcon {
                            anchors.fill: parent
                            icon: parent.visible ? WIcons.batteryIcon : ""
                            color: root.batteryColor
                        }
                    }

                    // The percent is used up: from here on time counts
                    Text {
                        id: leftText

                        visible: root.backup
                        anchors.left: parent.right
                        anchors.leftMargin: 2
                        anchors.verticalCenter: parent.verticalCenter
                        text: visible ? root.reserve.ending ? root.reserve.shortText : root.reserve.timeText : ""
                        color: root.batteryColor
                        font.family: Looks.font.family.ui
                        font.pixelSize: 12
                    }
                }
            }
        }
    }

    component IconHoverArea: FocusedScrollMouseArea {
        id: hoverArea

        required property Item iconItem

        hoverEnabled: true
        implicitHeight: 40 // all of the button; its own size, or the row would follow itself
        implicitWidth: 24
        onPressed: event => {
            event.accepted = false;
        }

        children: [hoverArea.iconItem]
    }

    property string menuFor: "network"

    altAction: () => {
        root.menuFor = volumeHoverArea.containsMouse ? "sound" : batteryHoverArea.containsMouse ? "battery" : "network";
        contextMenu.toggle();
    }

    BarMenu {
        id: contextMenu

        anchorItem: root
        barAtBottom: root.barAtBottom
        model: Menu.items(root.menuFor, root.services, root.screenName, null)
    }

    BarToolTip {
        barAtBottom: root.barAtBottom
        extraVisibleCondition: root.shouldShowTooltip && !root.checked && !contextMenu.active && internetHoverArea.containsMouse
        text: `${root.networkLabel}\n${root.services.network.internetText}`
    }

    BarToolTip {
        barAtBottom: root.barAtBottom
        extraVisibleCondition: root.shouldShowTooltip && !root.checked && !contextMenu.active && volumeHoverArea.containsMouse
        text: `${root.services.i18n.tr("Speakers")}: ${root.volumeLabel}`
    }

    BarToolTip {
        barAtBottom: root.barAtBottom
        extraVisibleCondition: root.shouldShowTooltip && !root.checked && !contextMenu.active && batteryHoverArea.containsMouse && Boolean(root.services.power.hasBattery) && !root.reserve?.panel
        text: (root.backup ? `${root.services.i18n.tr("Backup power")}: ${root.reserve.leftText}` : `${root.services.i18n.tr("Battery")}: ${Math.round(Number(root.services.power.batteryPercent ?? 0))}%${root.batteryLeft}`)
            + (root.services.brightness.canSet(root.screenName) ? `\n${root.services.i18n.tr("Scroll to change the brightness")}` : "")
    }
}
