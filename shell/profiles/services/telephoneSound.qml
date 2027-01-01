// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at headset.qml, and at WirePlumber, which plays every telephone that connects (telephone_sound.py).
// The music of a telephone on the loudspeakers of this computer, only for those the user switched on.
// Listens only while one that is not wanted is connected
import QtQuick
import Quickshell
import Caelestia.I18n
import Caelestia.Services
import qs.utils

Scope {
    id: root

    required property var bluetooth

    readonly property string title: Tr.tr("Play its sound here")
    readonly property string hint: Tr.tr("Its music comes from the loudspeakers of this computer. Off, it plays by itself")
    property string error: ""
    property string errorId: ""

    readonly property string unwanted: kept.settled ? root.bluetooth.devices.filter(d => d.connected && root.canPlay(d) && !root.isOn(d.id)).map(d => d.id).sort().join() : ""

    function canPlay(device: var): bool {
        return Boolean(device?.paired) && ["phone", "computer"].includes(device.icon);
    }

    function isOn(id: string): bool {
        return kept.values.playing.includes(id);
    }

    function setOn(id: string, on: bool): void {
        root.error = "";
        root.errorId = id;
        kept.change({ playing: [...kept.values.playing.filter(d => d !== id), ...(on ? [id] : [])] });
        if (on)
            helper.call(["play", id], said => {
                if (!said.ok && root.errorId === id && root.isOn(id))
                    root.error = Tr.tr("It did not connect its sound. Choose this computer in the Bluetooth settings of the telephone");
            }, null);
    }

    function silence(): void {
        if (root.unwanted !== "")
            helper.call(["silence", root.unwanted], said => {
                if (!said.ok)
                    console.warn(`[telephone] ${said.error}`);
            }, null);
    }

    onUnwantedChanged: root.silence()

    Kept {
        id: kept

        name: "telephone-sound"
        standards: ({ playing: [] })
    }

    BusWatch {
        enabled: root.unwanted !== ""
        service: "org.bluez"
        matches: ["org.freedesktop.DBus.ObjectManager InterfacesAdded", "org.freedesktop.DBus.Properties PropertiesChanged org.bluez.MediaTransport1"]
        onReceived: root.silence()
    }

    HelperProcess {
        id: helper

        script: "telephone_sound.py"
    }
}
