pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Caelestia.I18n
import qs.services

Scope {
    id: root

    // byItself: the light of the room moved it, nobody asked. along: it went with the screen where somebody works
    signal levelChanged(screenName: string, byItself: bool, along: bool)
    // Only now is it known how its light is changed
    signal wayFound(screenName: string)

    // Forward brightness changes from any source (keys, IPC, setLevel) to services.brightness.levelChanged.
    Variants {
        model: Brightness.monitors

        Scope {
            id: brightWatch

            required property var modelData

            Connections {
                target: brightWatch.modelData

                function onBrightnessChanged(): void {
                    root.levelChanged(brightWatch.modelData.modelData ? brightWatch.modelData.modelData.name : "", brightWatch.modelData.byItself, brightWatch.modelData.along);
                }

                function onStuck(): void {
                    root.levelChanged(brightWatch.modelData.modelData.name, false, false);
                }

                function onKnownChanged(): void {
                    if (brightWatch.modelData.known)
                        root.wayFound(brightWatch.modelData.modelData.name);
                }
            }
        }
    }

    function levelFor(screenName) {
        const mon = Brightness.getMonitor(screenName || "active");
        return mon && isFinite(mon.brightness) ? mon.brightness : 1.0;
    }

    // False while it is not known how, and where not even the picture can be darkened
    function canSet(screenName) {
        const mon = Brightness.getMonitor(screenName || "active");
        return Boolean(mon) && isFinite(mon.brightness) && mon.way !== "";
    }

    // Set again, not chosen: no panel shows it
    function restore(screenName: string, level: real): void {
        Brightness.getMonitor(screenName)?.follow(level);
    }

    function wayText(screenName: string): string {
        return Brightness.getMonitor(screenName)?.way === "picture" ? Tr.tr("This display cannot be dimmed itself, so its picture is darkened. That saves no power.") : "";
    }

    function setLevel(screenName, v) {
        const mon = Brightness.getMonitor(screenName || "active");
        if (mon)
            mon.setBrightness(Number(v) || 0);
    }

    readonly property bool canTogether: Brightness.canTogether
    readonly property bool together: Brightness.together

    function setTogether(on: bool): void {
        Brightness.setTogether(on);
    }

    // A notch of the wheel: 5 % up (1) or down (-1), never to fully dark
    function turn(screenName, d) {
        const mon = Brightness.getMonitor(screenName || "active");
        if (mon && root.canSet(screenName))
            mon.step(d * 0.05, mon.gentlest);
    }
}
