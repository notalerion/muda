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
        enabled: RuntimeState.inhibitIdle
        window: PanelWindow {
            implicitWidth: 0
            implicitHeight: 0
            color: "transparent"
            mask: Region {}
        }
    }

    InternalIpc.Handler {
        function isEnabled(): bool {
            return RuntimeState.inhibitIdle;
        }

        function toggle(): void {
            Power.keepAwake(RuntimeState.inhibitIdle ? -1 : 0);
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

        target: "idleInhibitor"
    }
}
