import QtQuick
import Quickshell
import Quickshell.Wayland
import Caelestia.State
import qs.services // qmllint disable unused-imports

Scope {
    id: root

    Connections {
        function onInhibitIdleChanged(): void {
            if (RuntimeState.inhibitIdle)
                RuntimeState.inhibitingIdleSince = new Date().getTime();
        }

        target: RuntimeState
    }

    IdleInhibitor {
        enabled: Power.awake && Power.awakeScreen
        window: holder.item
    }

    // Wayland wants a window for it; a window costs a thread and a GL context, so only while it is on
    LazyLoader {
        id: holder

        active: Power.awake && Power.awakeScreen

        PanelWindow {
            implicitWidth: 0
            implicitHeight: 0
            color: "transparent"
            mask: Region {}
        }
    }

    InternalIpc.Handler {
        function isEnabled(): bool {
            return Power.awake;
        }

        function toggle(): void {
            Power.keepAwake(Power.awake ? -1 : 0);
        }

        function enable(): void {
            Power.keepAwake(0);
        }

        function disable(): void {
            Power.keepAwake(-1);
        }

        function minutes(count: int): void {
            Power.keepAwake(Math.max(1, count));
        }

        function until(time: string): bool {
            return Power.keepAwakeUntil(time);
        }

        // One program more that keeps it awake while it runs
        function program(name: string): bool {
            const names = Power.programNames(name);
            if (names.length !== 1)
                return false;
            Power.setAwake("programs", [...Power.awakePrograms, names[0]].join(","));
            return true;
        }

        // key: screen or lid
        function set(key: string, on: bool): bool {
            if (!["screen", "lid"].includes(key))
                return false;
            Power.setAwake(key, on);
            return true;
        }

        // { awake, minutes (-1: no end), program, screen, lid, held, low, floor }
        function status(): string {
            return JSON.stringify({
                awake: Power.awake,
                minutes: Power.awakeMinutes,
                program: Power.awakeProgram,
                screen: Power.awakeScreen,
                lid: Power.awakeLid,
                held: Power.held,
                low: Power.tooLow,
                floor: Power.awakeFloor
            });
        }

        target: "idleInhibitor"
    }
}
