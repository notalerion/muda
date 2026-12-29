// SPDX-License-Identifier: GPL-3.0-or-later
// Adapted from end-4/dots-hyprland (modules/waffle/bar/SystemButton.qml), GPL-3.0.
pragma ComponentBehavior: Bound

import QtQuick
import "../../../styles/windows"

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

    horizontalPadding: 4
    checked: root.openSlot === "quickSettings"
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
                    color: Looks.colors.inactiveIcon

                    FluentIcon {
                        anchors.fill: parent
                        icon: WIcons.internetIcon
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
                    color: Looks.colors.inactiveIcon

                    FluentIcon {
                        anchors.fill: parent
                        icon: WIcons.volumeIcon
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
                iconItem: Item {
                    readonly property string glyph: Glyphs.battery(Number(root.services.power.batteryPercent ?? 0), Boolean(root.services.power.charging), String(root.services.power.profile) === "power-saver")

                    anchors.centerIn: parent
                    implicitWidth: 20
                    implicitHeight: 20

                    Text {
                        anchors.centerIn: parent
                        text: parent.glyph
                        color: Looks.colors.fg
                        renderType: Text.NativeRendering
                        font.family: Glyphs.family
                        font.pixelSize: 16
                    }

                    FluentIcon {
                        anchors.centerIn: parent
                        visible: batteryHoverArea.visible && parent.glyph === ""
                        icon: visible ? WIcons.batteryLevelIcon : ""
                        implicitSize: 19

                        FluentIcon {
                            anchors.fill: parent
                            icon: parent.visible ? WIcons.batteryIcon : ""
                        }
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
        root.menuFor = volumeHoverArea.containsMouse ? "sound" : batteryHoverArea.containsMouse ? "power" : "network";
        contextMenu.toggle();
    }

    BarMenu {
        id: contextMenu

        readonly property var choices: ({
                sound: [["Open volume mixer", "volume-mixer"], ["Sound settings", "sound"]],
                power: [["Power and sleep settings", "power"]],
                network: [["Network and Internet settings", "network"]]
            })

        anchorItem: root
        barAtBottom: root.barAtBottom
        model: contextMenu.choices[root.menuFor].map(c => ({
                    text: root.services.i18n.tr(c[0]),
                    action: () => root.services.session.openSettings(c[1])
                }))
    }

    BarToolTip {
        barAtBottom: root.barAtBottom
        extraVisibleCondition: root.shouldShowTooltip && !contextMenu.active && internetHoverArea.containsMouse
        text: `${root.networkLabel}\n${root.services.network.internetText}`
    }

    BarToolTip {
        barAtBottom: root.barAtBottom
        extraVisibleCondition: root.shouldShowTooltip && !contextMenu.active && volumeHoverArea.containsMouse
        text: `${root.services.i18n.tr("Speakers")}: ${root.volumeLabel}`
    }

    BarToolTip {
        barAtBottom: root.barAtBottom
        extraVisibleCondition: root.shouldShowTooltip && !contextMenu.active && batteryHoverArea.containsMouse && Boolean(root.services.power.hasBattery)
        text: `${root.services.i18n.tr("Battery")}: ${Math.round(Number(root.services.power.batteryPercent ?? 0))}%${root.services.power.charging ? " (" + root.services.i18n.tr("Charging") + ")" : ""}`
    }
}
