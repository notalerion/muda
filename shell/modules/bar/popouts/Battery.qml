pragma ComponentBehavior: Bound

import QtQuick
import Quickshell.Services.UPower
import Caelestia.Config
import Caelestia.I18n
import Caelestia.Scheme
import qs.components
import qs.components.controls
import qs.modules.nexus
import qs.services

Column {
    id: root

    readonly property var charge: SettingsKit.services?.battery ?? null

    Component.onCompleted: root.charge?.refresh()

    function formatSeconds(s: int): string {
        const day = Math.floor(s / 86400);
        const hr = Math.floor(s / 3600) % 24;
        const min = Math.floor(s / 60) % 60;

        let comps = [];
        if (day > 0)
            comps.push(Tr.trN("%n day", "%n days", day));
        if (hr > 0)
            comps.push(Tr.trN("%n hour", "%n hours", hr));
        if (min > 0)
            comps.push(Tr.trN("%n min", "%n mins", min));

        return comps.join(Tr.trCtx(", ", "duration component separator"));
    }

    function powerProfileToString(p: int): string {
        switch (p) {
        case PowerProfile.Balanced:
            return Tr.trCtx("Balanced", "power profile");
        case PowerProfile.Performance:
            return Tr.trCtx("Performance", "power profile");
        case PowerProfile.PowerSaver:
            return Tr.trCtx("Power saver", "power profile");
        default:
            return Tr.trCtx("Unknown", "power profile");
        }
    }

    function perfDegradationToString(p: int): string {
        switch (p) {
        case PerformanceDegradationReason.HighTemperature:
            return Tr.tr("The device is too hot");
        case PerformanceDegradationReason.LapDetected:
            return Tr.tr("The device is on a lap");
        default:
            return Tr.tr("Unknown reason");
        }
    }

    spacing: Tokens.spacing.medium
    width: Tokens.sizes.bar.batteryWidth * (Reserve.on ? 1.3 : 1)

    // Backup power: the time is what counts now, no longer the percent
    Loader {
        active: Reserve.on
        visible: active
        width: parent.width

        sourceComponent: Column {
            spacing: Tokens.spacing.medium

            StyledText {
                text: Tr.tr("Backup power")
                color: Colours.palette.onSurfaceVariant
            }

            StyledText {
                width: parent.width
                wrapMode: Text.WordWrap
                text: Reserve.leftText
                color: Reserve.urgent || Reserve.ending ? Colours.palette.error : Colours.palette.onSurface
                font: Tokens.font.title.large
            }

            StyledProgressBar {
                width: parent.width
                implicitHeight: Tokens.padding.extraSmall
                value: Reserve.part
                fgColour: Reserve.urgent || Reserve.ending ? Colours.palette.error : Colours.palette.primary
            }

            StyledText {
                width: parent.width
                wrapMode: Text.WordWrap
                text: Tr.tr("The battery shows 0%. This is a part kept back for you to save your work. Plug in the charger and everything is as before.")
                color: Colours.palette.onSurfaceVariant
                font: Tokens.font.body.small
            }

            StyledText {
                visible: text !== ""
                width: parent.width
                wrapMode: Text.WordWrap
                text: Reserve.saving.join("  ·  ")
                color: Colours.palette.onSurfaceVariant
                font: Tokens.font.label.small
            }

            Flow {
                width: parent.width
                spacing: Tokens.spacing.small

                TextButton {
                    visible: Nmcli.wifiEnabled && !Reserve.wifiOff
                    type: TextButton.Tonal
                    text: Reserve.wifiGain > 0 ? Tr.tr("Turn Wi-Fi off, +%1 min").arg(Reserve.wifiGain) : Tr.tr("Turn Wi-Fi off")
                    onClicked: Reserve.turnWifiOff()
                }

                TextButton {
                    type: TextButton.Tonal
                    text: Tr.tr("Shut down now")
                    onClicked: Reserve.shutDown()
                }
            }
        }
    }

    StyledText {
        visible: UPower.displayDevice.isLaptopBattery && !Reserve.on
        text: Tr.trCtx("Remaining: %1%", "battery remaining").arg(Reserve.percent) + (Reserve.showReal && Reserve.enabled ? ` (${Tr.tr("Really %1%").arg(Reserve.realPercent)})` : "")
    }

    StyledText {
        visible: !Reserve.on
        width: parent.width
        wrapMode: Text.WordWrap

        text: {
            const dev = UPower.displayDevice;
            if (!dev.isLaptopBattery)
                return Tr.tr("Power profile: %1").arg(root.powerProfileToString(Power.hasProfiles ? PowerProfiles.profile : PowerProfile.Balanced));

            if (UPower.onBattery) {
                const time = root.formatSeconds(Reserve.secondsLeft);
                if (time)
                    return Tr.tr("Time remaining: %1").arg(time);
                return Tr.tr("Calculating remaining battery life...");
            }

            if (root.charge?.resting)
                return Tr.tr("Plugged in, not charging");
            if (dev.timeToFull > 0)
                return Tr.tr("Time until charged: %1").arg(root.formatSeconds(dev.timeToFull));
            if (Math.round(dev.percentage * 100) === 100)
                return Tr.tr("Fully charged!");
            return Tr.tr("Calculating time until charged...");
        }
    }

    StyledText {
        visible: Boolean(root.charge?.limited)
        text: root.charge?.limit > 0 ? Tr.tr("Limited to %1%").arg(root.charge.limit) : Tr.tr("Limited")
    }

    Loader {
        asynchronous: true
        anchors.horizontalCenter: parent.horizontalCenter

        active: Power.hasProfiles && PowerProfiles.degradationReason !== PerformanceDegradationReason.None

        height: active ? ((item as Item)?.implicitHeight ?? 0) : 0

        sourceComponent: StyledRect {
            implicitWidth: child.implicitWidth + Tokens.padding.medium * 2
            implicitHeight: child.implicitHeight + Tokens.padding.large

            color: Colours.palette.error
            radius: Tokens.rounding.large

            Column {
                id: child

                anchors.centerIn: parent

                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: Tokens.spacing.small

                    MaterialIcon {
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.verticalCenterOffset: -font.pointSize / 10

                        text: "warning"
                        color: Colours.palette.onError
                    }

                    StyledText {
                        anchors.verticalCenter: parent.verticalCenter
                        // TRANSLATORS: charger or thermal warning: the battery cannot draw full power
                        text: Tr.tr("Performance degraded")
                        color: Colours.palette.onError
                        font: Tokens.font.title.small
                    }

                    MaterialIcon {
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.verticalCenterOffset: -font.pointSize / 10

                        text: "warning"
                        color: Colours.palette.onError
                    }
                }

                StyledText {
                    anchors.horizontalCenter: parent.horizontalCenter

                    text: root.perfDegradationToString(PowerProfiles.degradationReason)
                    color: Colours.palette.onError
                }
            }
        }
    }

    StyledRect {
        id: profiles

        visible: Power.hasProfiles && !Reserve.on // the least the computer can do is set already
        property string current: {
            const p = Power.hasProfiles ? PowerProfiles.profile : PowerProfile.Balanced;
            if (p === PowerProfile.PowerSaver)
                return saver.icon;
            if (p === PowerProfile.Performance)
                return perf.icon;
            return balance.icon;
        }

        anchors.horizontalCenter: parent.horizontalCenter

        implicitWidth: saver.implicitHeight + balance.implicitHeight + perf.implicitHeight + Tokens.padding.medium * 2 + Tokens.spacing.largeIncreased * 2
        implicitHeight: Math.max(saver.implicitHeight, balance.implicitHeight, perf.implicitHeight) + Tokens.padding.small

        color: Colours.tPalette.surfaceContainer
        radius: Tokens.rounding.full

        StyledRect {
            id: indicator

            color: Colours.palette.primary
            radius: Tokens.rounding.full
            state: profiles.current

            states: [
                State {
                    name: saver.icon

                    Fill {
                        item: saver
                    }
                },
                State {
                    name: balance.icon

                    Fill {
                        item: balance
                    }
                },
                State {
                    name: perf.icon

                    Fill {
                        item: perf
                    }
                }
            ]

            transitions: Transition {
                AnchorAnim {}
            }
        }

        Profile {
            id: saver

            anchors.verticalCenter: parent.verticalCenter
            anchors.left: parent.left
            anchors.leftMargin: Tokens.padding.extraSmall

            profile: PowerProfile.PowerSaver
            icon: "energy_savings_leaf"
        }

        Profile {
            id: balance

            anchors.centerIn: parent

            profile: PowerProfile.Balanced
            icon: "balance"
        }

        Profile {
            id: perf

            anchors.verticalCenter: parent.verticalCenter
            anchors.right: parent.right
            anchors.rightMargin: Tokens.padding.extraSmall

            profile: PowerProfile.Performance
            icon: "rocket_launch"
        }
    }

    component Fill: AnchorChanges {
        required property Item item

        target: indicator
        anchors.left: item.left
        anchors.right: item.right
        anchors.top: item.top
        anchors.bottom: item.bottom
    }

    component Profile: Item {
        required property string icon
        required property int profile

        implicitWidth: icon.implicitHeight + Tokens.padding.small
        implicitHeight: icon.implicitHeight + Tokens.padding.small

        StateLayer {
            radius: Tokens.rounding.full
            color: profiles.current === parent.icon ? Colours.palette.onPrimary : Colours.palette.onSurface
            onClicked: PowerProfiles.profile = parent.profile
        }

        MaterialIcon {
            id: icon

            anchors.centerIn: parent

            text: parent.icon
            fontStyle: Tokens.font.icon.large
            color: profiles.current === text ? Colours.palette.onPrimary : Colours.palette.onSurfaceVariant
            fill: profiles.current === text ? 1 : 0

            Behavior on fill {
                Anim {
                    type: Anim.DefaultEffects
                }
            }
        }
    }
}
