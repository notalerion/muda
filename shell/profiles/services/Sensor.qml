// SPDX-License-Identifier: GPL-3.0-or-later
// From: rotation.qml, which had it for the turning alone
// One sensor of iio-sensor-proxy: whether this computer has it, and what it says while it is read
import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia.Services

Scope {
    id: root

    required property string has
    required property string option
    property bool looked: false
    property bool reads: false
    property bool there: false

    signal heard(line: string)

    // udev starts iio-sensor-proxy only where there is a sensor, and a call does not start it
    Process {
        id: ask

        running: root.looked
        command: ["busctl", "--system", "get-property", "net.hadess.SensorProxy", "/net/hadess/SensorProxy", "net.hadess.SensorProxy", root.has]
        stdout: StdioCollector {
            onStreamFinished: root.there = text.trim() === "b true"
        }
        stderr: StdioCollector {}
    }

    BusWatch {
        enabled: root.looked
        service: "net.hadess.SensorProxy"
        matches: ["org.freedesktop.DBus.Properties PropertiesChanged net.hadess.SensorProxy"]
        onReceived: (member, names) => {
            if (member === "NameOwnerChanged" || names.includes(root.has))
                ask.running = true;
        }
    }

    // It holds the sensor as long as it runs
    Process {
        running: root.reads
        command: ["env", "LC_ALL=C", "setpriv", "--pdeathsig", "TERM", "monitor-sensor", root.option]
        stdout: SplitParser {
            onRead: line => root.heard(line)
        }
    }
}
