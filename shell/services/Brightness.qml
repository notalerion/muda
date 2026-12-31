pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Caelestia.Config
import qs.profiles.services
import qs.services

Singleton {
    id: root

    property list<var> ddcMonitors: []
    readonly property var ddcMonitorMap: {
        const map = {};
        for (const m of ddcMonitors)
            map[m.connector] = m;
        return map;
    }
    readonly property list<Monitor> monitors: variants.instances
    property bool appleDisplayPresent: false

    function getMonitorForScreen(screen: ShellScreen): var {
        return monitors.find(m => m.modelData === screen);
    }

    // "active", "model:", "serial:" or "id:" with its value, or the name of the output
    function getMonitor(query: string): var {
        const [, kind, value] = query.match(/^(model|serial|id):(.*)$/) ?? [null, query === "active" ? query : "name", query];
        const fits = ({
                active: m => Hypr.monitorFor(m.modelData)?.focused,
                model: m => m.modelData.model === value,
                serial: m => m.modelData.serialNumber === value,
                id: m => Hypr.monitorFor(m.modelData)?.id === parseInt(value, 10),
                name: m => m.modelData.name === value
            })[kind];
        return monitors.find(fits);
    }

    function step(by: real): void {
        const monitor = getMonitor("active");
        monitor?.setBrightness(monitor.brightness + by);
    }

    function increaseBrightness(): void {
        step(GlobalConfig.services.brightnessIncrement);
    }

    function decreaseBrightness(): void {
        step(-GlobalConfig.services.brightnessIncrement);
    }

    onMonitorsChanged: {
        ddcMonitors = [];
        // One screen that does not say all of it must not hide the others
        screens.call(["ddcutil", "detect", "--brief"], said => {
            root.ddcMonitors = said.text.trim().split("\n\n").filter(d => d.startsWith("Display ")).map(d => ({
                        busNum: d.match(/I2C bus:[ ]*\/dev\/i2c-([0-9]+)/)?.[1],
                        connector: d.match(/DRM connector:\s+(.*)/)?.[1].replace(/^card\d+-/, "") // strip "card1-"
                    })).filter(m => m.busNum && m.connector);
        });
    }

    Variants {
        id: variants

        model: Quickshell.screens // Don't respect excluded screens cause ipc

        Monitor {}
    }

    HelperProcess {
        id: screens

        script: "env"
        text: true
        Component.onCompleted: call(["asdbctl", "get"], said => root.appleDisplayPresent = said.text.trim().length > 0)
    }

    InternalIpc.Handler {
        function get(): real {
            return getFor("active");
        }

        // Allows searching by active/model/serial/id/name
        function getFor(query: string): real {
            return root.getMonitor(query)?.brightness ?? -1;
        }

        function set(value: string): string {
            return setFor("active", value);
        }

        // Handles brightness value like brightnessctl: 0.1, +0.1, 0.1-, 10%, +10%, 10%-
        function setFor(query: string, value: string): string {
            const monitor = root.getMonitor(query);
            if (!monitor)
                return "Invalid monitor: " + query;

            const [, plus, number, percent, minus] = value.match(/^(\+?)(\d*\.?\d+)(%?)(-?)$/) ?? [];
            if (number === undefined || plus && minus)
                return `Invalid brightness format: ${value}\nExpected: 0.1, +0.1, 0.1-, 10%, +10%, 10%-`;

            const amount = parseFloat(number) / (percent ? 100 : 1);
            monitor.setBrightness(plus ? monitor.brightness + amount : minus ? monitor.brightness - amount : amount);

            return `Set monitor ${monitor.modelData.name} brightness to ${+monitor.brightness.toFixed(2)}`;
        }

        target: "brightness"
    }

    component Monitor: QtObject {
        id: monitor

        required property ShellScreen modelData
        readonly property var ddcInfo: root.ddcMonitorMap[modelData.name] ?? null
        readonly property bool isDdc: ddcInfo !== null
        readonly property string busNum: ddcInfo?.busNum ?? ""
        readonly property bool isAppleDisplay: root.appleDisplayPresent && modelData.model.startsWith("StudioDisplay")
        property real brightness
        property real queuedBrightness: NaN

        readonly property HelperProcess asker: HelperProcess {
            script: "env"
            text: true
        }

        readonly property Timer timer: Timer {
            interval: 500
            onTriggered: {
                if (!isNaN(monitor.queuedBrightness)) {
                    monitor.setBrightness(monitor.queuedBrightness);
                    monitor.queuedBrightness = NaN;
                }
            }
        }

        function setBrightness(value: real): void {
            value = Math.max(0, Math.min(1, value));
            const rounded = Math.round(value * 100);

            // Before the look whether it changes: back to what it was takes the place of the waiting wish too
            if (isDdc && timer.running) {
                queuedBrightness = value;
                return;
            }

            if (Math.round(brightness * 100) === rounded)
                return;

            brightness = value;

            if (isAppleDisplay)
                Quickshell.execDetached(["asdbctl", "set", rounded]);
            else if (isDdc)
                Quickshell.execDetached(["ddcutil", "-b", busNum, "setvcp", "10", rounded]);
            else
                Quickshell.execDetached(["brightnessctl", "s", `${rounded}%`]);

            if (isDdc)
                timer.restart();
        }

        function initBrightness(): void {
            if (isAppleDisplay)
                asker.call(["asdbctl", "get"], said => monitor.brightness = parseInt(said.text) / 101);
            else
                asker.call(isDdc ? ["ddcutil", "-b", busNum, "getvcp", "10", "--brief"] : ["sh", "-c", "echo a b c $(brightnessctl g) $(brightnessctl m)"], said => {
                    const [, , , cur, max] = said.text.split(" ");
                    monitor.brightness = parseInt(cur) / parseInt(max);
                });
        }

        onBusNumChanged: initBrightness()
        Component.onCompleted: initBrightness()
    }
}
