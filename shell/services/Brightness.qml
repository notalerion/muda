pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Caelestia.Config
import Caelestia.I18n
import qs.profiles.services
import qs.services
import qs.utils
import "../profiles/services/displays.js" as Screens

Singleton {
    id: root

    // byItself: the light of the room moved it, nobody asked. along: it went with the screen where somebody works
    signal levelChanged(screenName: string, byItself: bool, along: bool)
    // Only now is it known how its light is changed
    signal wayFound(screenName: string)

    property list<var> ddcMonitors: []
    readonly property var ddcMonitorMap: {
        const map = {};
        for (const m of ddcMonitors)
            map[m.connector] = m;
        return map;
    }
    readonly property list<Monitor> monitors: variants.instances
    readonly property var panel: root.monitors.find(m => m.screenName !== "" && Screens.isPanel(m.screenName)) ?? null
    property bool appleDisplayPresent: false
    // Names of the screens that ddcutil has looked for, and of those that ever answered it: one still waking up is no screen without a way
    property list<string> asked: []
    property list<string> answered: []
    readonly property real darkestPicture: 0.3

    function pictureLight(level: real): real {
        return root.darkestPicture + (1 - root.darkestPicture) * level;
    }

    Kept {
        id: choice

        name: "brightness"
        standards: ({ together: false })
    }

    readonly property var dimmable: root.monitors.filter(m => m.canDim)
    readonly property bool canTogether: root.dimmable.length > 1
    readonly property bool together: root.canTogether && choice.values.together
    onTogetherChanged: root.monitors.forEach(m => m.pastEnd = 0)

    function setTogether(together: bool): void {
        choice.change({ together });
    }

    function move(leader: var, by: real, lowest: real): void {
        const before = leader.brightness;
        const group = root.together && leader.way !== "" ? [leader, ...root.dimmable.filter(m => m !== leader)] : [leader];
        const ends = group.map(m => m === leader ? lowest : m.gentlest);
        const untilAllEnd = Math.max(0, ...group.map((m, i) => by > 0 ? 1 - m.brightness - m.pastEnd : m.brightness + m.pastEnd - ends[i]));
        const step = Math.sign(by) * Math.min(Math.abs(by), untilAllEnd);
        group.forEach((m, i) => m.go(step, ends[i], m !== leader));
        if (leader.brightness === before && Math.abs(leader.pastEnd) > 0.01)
            leader.stuck();
    }

    function levelFor(screenName: string): real {
        const level = root.getMonitor(screenName || "active")?.brightness ?? NaN;
        return isFinite(level) ? level : 1;
    }

    // False while it is not known how, and where not even the picture can be darkened
    function canSet(screenName: string): bool {
        return root.dimmable.includes(root.getMonitor(screenName || "active"));
    }

    function setLevel(screenName: string, level: real): void {
        root.getMonitor(screenName || "active")?.setBrightness(level);
    }

    // Set again, not chosen: no panel shows it
    function restore(screenName: string, level: real): void {
        root.getMonitor(screenName)?.follow(level);
    }

    // A notch of the wheel: 5 % up (1) or down (-1), never to fully dark
    function turn(screenName: string, by: int): void {
        const monitor = root.getMonitor(screenName || "active");
        if (root.dimmable.includes(monitor))
            monitor.step(by * 0.05, monitor.gentlest);
    }

    function wayText(screenName: string): string {
        return root.getMonitor(screenName)?.way === "picture" ? Tr.tr("This display cannot be dimmed itself, so its picture is darkened. That saves no power.") : "";
    }

    function getMonitorForScreen(screen: ShellScreen): var {
        return monitors.find(m => m.modelData === screen);
    }

    // "active", "model:", "serial:" or "id:" with its value, or the name of the output
    function getMonitor(query: string): var {
        const [, kind, value] = query.match(/^(model|serial|id):(.*)$/) ?? [null, query === "active" ? query : "name", query];
        const fits = ({
                active: m => Hypr.monitorFor(m.modelData)?.focused,
                model: m => m.modelData?.model === value,
                serial: m => m.modelData?.serialNumber === value,
                id: m => Hypr.monitorFor(m.modelData)?.id === parseInt(value, 10),
                name: m => m.screenName === value
            })[kind];
        return monitors.find(fits);
    }

    function step(by: real): void {
        const monitor = getMonitor("active");
        monitor?.step(by);
    }

    function increaseBrightness(): void {
        step(GlobalConfig.services.brightnessIncrement);
    }

    function decreaseBrightness(): void {
        step(-GlobalConfig.services.brightnessIncrement);
    }

    onMonitorsChanged: {
        const names = monitors.map(m => m.screenName).filter(Boolean);
        asked = asked.filter(name => names.includes(name));
        answered = answered.filter(name => names.includes(name));
        ddcMonitors = ddcMonitors.filter(m => names.includes(m.connector));
        if (!appleDisplayPresent && monitors.some(m => m.modelData?.model?.startsWith("StudioDisplay")))
            screens.call(["asdbctl", "get"], said => root.appleDisplayPresent = said.text.trim().length > 0);
        if (names.every(name => Screens.isPanel(name))) {
            asked = names;
            return;
        }
        // One screen that does not say all of it must not hide the others
        screens.call(["ddcutil", "detect", "--brief"], said => {
            root.ddcMonitors = said.text.trim().split("\n\n").filter(d => d.startsWith("Display ")).map(d => ({
                        busNum: d.match(/I2C bus:[ ]*\/dev\/i2c-([0-9]+)/)?.[1],
                        connector: d.match(/DRM connector:\s+(.*)/)?.[1].replace(/^card\d+-/, "") // strip "card1-"
                    })).filter(m => m.busNum && m.connector);
            root.monitors.forEach(m => m.unanswered = 0);
            root.answered = [...new Set([...root.answered, ...root.ddcMonitors.map(m => m.connector)])];
            root.asked = names.filter(name => root.monitors.some(m => m.screenName === name));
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
    }

    Binding {
        target: ScreenColours
        property: "levels"
        value: root.monitors.filter(m => m.screenName !== "" && m.light < 1).reduce((levels, m) => Object.assign(levels, { [m.screenName]: m.light }), {})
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
            if (plus || minus)
                monitor.step(plus ? amount : -amount);
            else
                monitor.setBrightness(amount);

            return `Set monitor ${monitor.screenName} brightness to ${+monitor.brightness.toFixed(2)}`;
        }

        target: "brightness"
    }

    component Monitor: QtObject {
        id: monitor

        required property ShellScreen modelData
        readonly property string screenName: modelData?.name ?? ""
        readonly property var ddcInfo: root.ddcMonitorMap[screenName] ?? null
        readonly property bool isDdc: ddcInfo !== null
        readonly property string busNum: ddcInfo?.busNum ?? ""
        readonly property bool isAppleDisplay: root.appleDisplayPresent && Boolean(modelData?.model?.startsWith("StudioDisplay"))
        property int unanswered: 0
        readonly property bool silent: unanswered >= 2
        property bool hasBacklight: screenName !== "" && Screens.isPanel(screenName)
        readonly property string way: {
            if (isAppleDisplay)
                return "apple";
            if (isDdc && !silent)
                return "ddc";
            if (hasBacklight)
                return "backlight";
            const none = screenName !== "" && root.asked.includes(screenName) && (silent || !root.answered.includes(screenName));
            return none && ScreenColours.there ? "picture" : "";
        }
        readonly property real light: way === "picture" ? root.pictureLight(brightness) : 1
        property real brightness: NaN
        readonly property bool canDim: way !== "" && isFinite(brightness)
        property bool known: false
        property bool byItself: false
        property bool along: false
        property real pastEnd: 0
        readonly property real lampStillOn: 0.01
        readonly property real gentlest: Math.min(brightness, 0.05)

        readonly property HelperProcess asker: HelperProcess {
            script: "env"
            text: true
        }

        readonly property HelperProcess sender: HelperProcess {
            script: "env"
            text: true
            latest: true
            limit: 10
        }

        signal stuck()
        signal chosen(level: real)

        function follow(value: real): void {
            byItself = true;
            take(value);
            byItself = false;
            pastEnd = 0;
        }

        function setBrightness(value: real): void {
            if (isFinite(brightness))
                root.move(monitor, Math.max(lampStillOn, Math.min(1, value)) - brightness - pastEnd, lampStillOn);
            else
                take(value);
        }

        function step(by: real, lowest = monitor.lampStillOn): void {
            if (isFinite(brightness))
                root.move(monitor, by, lowest);
        }

        function go(by: real, lowest: real, led: bool): void {
            const place = brightness + pastEnd + by;
            const level = Math.max(lowest, Math.min(1, place));
            along = led;
            take(level);
            along = false;
            pastEnd = place - brightness;
        }

        function take(value: real): void {
            if (way === "")
                return;
            value = Math.max(lampStillOn, Math.min(1, value));
            if (!byItself)
                chosen(value);
            const lamp = Math.round(value * 100);
            if (Math.round(brightness * 100) === lamp)
                return;
            brightness = value;

            if (way === "apple")
                Quickshell.execDetached(["asdbctl", "set", lamp]);
            else if (way === "ddc")
                sender.call(["ddcutil", "-b", busNum, "setvcp", "10", lamp]);
            else if (way === "backlight")
                Quickshell.execDetached(["brightnessctl", "s", `${lamp}%`]);
        }

        function found(level: real): void {
            brightness = level;
            pastEnd = 0;
            known = isFinite(level);
        }

        function initBrightness(): void {
            if (way === "apple")
                asker.call(["asdbctl", "get"], said => monitor.found(parseInt(said.text) / 101));
            else if (way === "ddc")
                asker.call(["ddcutil", "-b", busNum, "getvcp", "10", "--brief"], said => {
                    monitor.foundOf(said);
                    if (monitor.known)
                        return;
                    monitor.unanswered++;
                    if (!monitor.silent)
                        monitor.initBrightness();
                });
            else if (way === "backlight")
                asker.call(["brightnessctl", "-c", "backlight", "-m"], said => {
                    const [, , cur, , max] = said.text.split(",");
                    monitor.found(parseInt(cur) / parseInt(max));
                    monitor.hasBacklight = monitor.known;
                });
            else if (way === "picture") {
                byItself = true;
                found(1);
                byItself = false;
            } else {
                known = false;
            }
        }

        function foundOf(said: var): void {
            const [, , , cur, max] = said.text.split(" ");
            found(parseInt(cur) / parseInt(max));
        }

        onBrightnessChanged: root.levelChanged(screenName, byItself, along)
        onStuck: root.levelChanged(screenName, false, false)
        onKnownChanged: {
            if (known && screenName !== "")
                root.wayFound(screenName);
        }
        onWayChanged: Qt.callLater(initBrightness)
        onBusNumChanged: {
            unanswered = 0;
            Qt.callLater(initBrightness);
        }
        Component.onCompleted: Qt.callLater(initBrightness)
    }
}
