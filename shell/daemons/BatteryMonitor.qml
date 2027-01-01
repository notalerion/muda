import QtQuick
import Quickshell
import Quickshell.Services.UPower
import Caelestia
import Caelestia.Config
import Caelestia.I18n
import qs.modules.look
import qs.profiles.services
import qs.services

Scope {
    id: root

    readonly property list<var> warnLevels: [...GlobalConfig.general.battery.warnLevels.values].sort((a, b) => a.level - b.level)
    property real lastPercentage: 100

    function tell(level: int, critical: bool): void {
        // One notice at 10 %, the same in every style; what comes at 20 is only the energy saver
        if (level > 10 || critical)
            return;
        notices.tell(Tr.tr("Battery is low"), (Reserve.enabled ? Tr.tr("%1% left. After that there is backup power for a few minutes.") : Tr.tr("%1% left.")).arg(Math.max(1, Math.round(Reserve.charge))), "battery-low", { about: "battery", options: ["-u", "critical"] });
    }

    Notices {
        id: notices

        app: Tr.tr("Power")
    }

    DeviceBatteries {}

    function handleBatteryWarnings(): void {
        // As shown: the backup power (Reserve.qml) says itself when it begins, and switches off at the end
        const p = Reserve.charge;

        if (!Charge.falling) {
            root.lastPercentage = p;
            return;
        }

        if (root.lastPercentage >= 0 && !Reserve.on) {
            for (const level of root.warnLevels) {
                if (p <= level.level && root.lastPercentage > level.level) {
                    if (level.level <= 10 || level.critical)
                        Sounds.happened("battery");
                    // A style of its own does not show these, with backup power nobody does: it says itself when it begins.
                    // And the joke of Caelestia at 10 % hides that it is serious
                    if (Look.kit || Reserve.enabled || String(level.title).includes("Did you see the previous message?")) {
                        root.tell(level.level, level.critical);
                        break;
                    }
                    Toaster.toast(Tr.trMarked(level.title ?? Tr.tr("Battery warning")), Tr.trMarked(level.message ?? Tr.tr("Battery level is low")), level.icon ?? "battery_android_alert", level.critical ? Toast.Error : Toast.Warning);
                    break;
                }
            }
        }

        root.lastPercentage = p;
    }

    Connections {
        function onOnBatteryChanged(): void {
            if (!UPower.displayDevice.ready)
                return;

            Sounds.happened(UPower.onBattery ? "unplugged" : "plugged");
            if (UPower.onBattery) {
                if (GlobalConfig.utilities.toasts.chargingChanged)
                    Toaster.toast(Tr.tr("Charger unplugged"), Tr.tr("Battery is discharging"), "power_off");
            } else {
                if (GlobalConfig.utilities.toasts.chargingChanged)
                    Toaster.toast(Tr.tr("Charger plugged in"), Tr.tr("Battery is charging"), "power");
                root.lastPercentage = 100;
                notices.takeBack("battery");
            }
        }

        target: UPower
    }

    Connections {
        function onFallingChanged(): void {
            if (Charge.falling)
                root.handleBatteryWarnings();
        }

        target: Charge
    }

    Connections {
        function onReadyChanged(): void {
            if (!UPower.displayDevice.ready)
                return;
            root.handleBatteryWarnings();
        }

        target: UPower.displayDevice
    }

    Connections {
        function onBegun(): void {
            notices.takeBack("battery");
        }

        function onChargeChanged(): void {
            if (!UPower.displayDevice.ready)
                return;
            root.handleBatteryWarnings();
        }

        target: Reserve
    }
}
