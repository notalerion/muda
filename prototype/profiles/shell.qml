import QtQuick
import Quickshell
import Quickshell.Io

ShellRoot {
    id: root

    settings.watchFiles: false

    Services {
        id: shellServices
    }

    SlotBus {
        id: shellBus
    }

    StubLockHost {
        id: stubLockHost

        services: shellServices
        bus: shellBus
    }

    ProfileManager {
        id: manager

        services: shellServices
        bus: shellBus
        engineHosts: ({
            lock: stubLockHost
        })
    }

    IpcHandler {
        target: "profile"

        function switchTo(name: string): string {
            return manager.switchProfile(name);
        }

        function current(): string {
            return manager.currentProfile;
        }

        function status(): string {
            return manager.statusJson();
        }
    }

    Component.onCompleted: {
        const initial = Quickshell.env("MUDA_PROFILE") || "default";
        const res = JSON.parse(manager.switchProfile(initial));
        if (!res.ok && initial !== "default")
            manager.switchProfile("default");
    }
}
