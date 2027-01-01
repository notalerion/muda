// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at modules/widgets/batteries, which has the same list, and at UPowerDevice of Quickshell, which has no level and no serial
import QtQuick
import Quickshell
import Quickshell.Services.UPower
import Caelestia.I18n
import qs.profiles.services
import qs.utils

Scope {
    id: root

    readonly property int lowAt: 15
    readonly property int fullAgainAt: 25

    // A level in words comes as a number: Low 10, Critical 5, Unknown 50
    // https://gitlab.freedesktop.org/upower/upower/-/blob/v1.91.2/src/linux/up-device-supply.c#L200
    readonly property var fromWords: [10, 5]
    readonly property var saysNothing: [0, 50]

    readonly property var chargingStates: [UPowerDeviceState.Charging, UPowerDeviceState.PendingCharge, UPowerDeviceState.FullyCharged]
    readonly property var icons: ({
            [UPowerDeviceType.Mouse]: "input-mouse",
            [UPowerDeviceType.Touchpad]: "input-touchpad",
            [UPowerDeviceType.Keyboard]: "input-keyboard",
            [UPowerDeviceType.GamingInput]: "input-gaming",
            [UPowerDeviceType.Tablet]: "input-tablet",
            [UPowerDeviceType.Pen]: "input-tablet",
            [UPowerDeviceType.Phone]: "phone",
            [UPowerDeviceType.Headset]: "audio-headset",
            [UPowerDeviceType.Headphones]: "audio-headphones",
            [UPowerDeviceType.Speakers]: "audio-speakers",
            [UPowerDeviceType.OtherAudio]: "audio-speakers"
        })

    readonly property var readings: UPower.devices.values.filter(d => d.ready && d.isPresent && !d.powerSupply && d.type !== UPowerDeviceType.LinePower).map(d => ({
                name: d.model.trim() || Tr.tr("Device"),
                icon: root.icons[d.type] ?? "",
                percent: Math.round(d.percentage * 100),
                charging: root.chargingStates.includes(d.state)
            })).filter(r => !root.saysNothing.includes(r.percent))
    onReadingsChanged: Qt.callLater(root.look)

    function oneForEachName(readings: var): var {
        const byName = new Map();
        for (const r of readings) {
            const twin = byName.get(r.name);
            byName.set(r.name, twin ? {
                name: r.name,
                icon: twin.icon || r.icon,
                percent: Math.min(twin.percent, r.percent),
                charging: twin.charging || r.charging
            } : r);
        }
        return [...byName.values()];
    }

    function look(): void {
        if (!told.settled)
            return;
        for (const battery of root.oneForEachName(root.readings)) {
            const known = told.values[battery.name] === true;
            if (known && battery.percent >= root.fullAgainAt) {
                told.change({ [battery.name]: undefined });
            } else if (!known && battery.percent <= root.lowAt && !battery.charging) {
                told.change({ [battery.name]: true });
                root.tell(battery);
            }
        }
    }

    function tell(battery: var): void {
        const left = root.fromWords.includes(battery.percent) ? Tr.tr("About %1% left.") : Tr.tr("%1% left.");
        notices.tell(Tr.tr("Battery is low: %1").arg(battery.name), left.arg(battery.percent), battery.icon || "battery-low");
    }

    Notices {
        id: notices

        app: "Muda"
    }

    Kept {
        id: told

        name: "device-batteries-told"
        folder: Paths.state
        onSettledChanged: Qt.callLater(root.look)
    }
}
