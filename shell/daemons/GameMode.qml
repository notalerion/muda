import QtQuick
import Quickshell
import Caelestia
import Caelestia.Config
import Caelestia.I18n
import Caelestia.State
import qs.services

Scope {
    id: root

    function applyGameMode(): void {
        Hypr.extras.applyOptions(GlobalConfig.utilities.gameMode.options);
    }
    function syncScheduler(on: bool): void {
        Quickshell.execDetached(["sh", "-c", '[ -x /usr/local/lib/muda/muda-scx ] && [ -f /usr/share/polkit-1/actions/org.muda.scx.policy ] && [ -x /usr/bin/scx_lavd ] && exec pkexec /usr/local/lib/muda/muda-scx "$1" || exit 0', "sh", on ? "on" : "off"]);
    }


    function syncState(enableDisable: bool): void {
        Sent.hold("gameMode", RuntimeState.gameMode ? root.applyGameMode : null);
        if (RuntimeState.gameMode) {
            root.applyGameMode();
            root.syncScheduler(true);
            if (GlobalConfig.utilities.toasts.gameModeChanged)
                Toaster.toast(Tr.tr("Game mode enabled"), Tr.tr("Disabled Hyprland animations, blur, gaps and shadows"), "gamepad");
        } else if (enableDisable) {
            Hypr.extras.message("reload");
            root.syncScheduler(false);
            if (GlobalConfig.utilities.toasts.gameModeChanged)
                Toaster.toast(Tr.tr("Game mode disabled"), Tr.tr("Hyprland settings restored"), "gamepad");
        }
    }

    Component.onCompleted: syncState(false)

    Connections {
        function onGameModeChanged(): void {
            root.syncState(true);
        }

        target: RuntimeState
    }

    InternalIpc.Handler {
        function isEnabled(): bool {
            return RuntimeState.gameMode;
        }

        function toggle(): void {
            RuntimeState.gameMode = !RuntimeState.gameMode;
        }

        function enable(): void {
            RuntimeState.gameMode = true;
        }

        function disable(): void {
            RuntimeState.gameMode = false;
        }

        target: "gameMode"
    }
}
