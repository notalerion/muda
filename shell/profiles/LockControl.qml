import QtQuick
import Quickshell
import Caelestia.Services
import qs.components.misc
import qs.services

// Single shared owner of the lock/unlock global shortcuts and "lock" IPC target.
// Both Caelestia's Lock.qml (no profile) and LockHost.qml (active profile) listen to SessionManager.
Scope {
    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "lock"
        description: "Lock the current session"
        onPressed: SessionManager.lockRequested()
    }

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "unlock"
        description: "Unlock the current session"
        onPressed: SessionManager.unlockRequested()
    }

    Connections {
        target: SessionManager

        function onLockedChanged(): void {
            if (!SessionManager.locked)
                Hypr.extras.batchRequest(["j/locked"], now => {
                    if (!now.locked)
                        Hypr.extras.message('eval require("hyprland.handover").after_unlock()');
                });
        }
    }

    InternalIpc.Handler {
        function lock(): void {
            SessionManager.lockRequested();
        }

        function unlock(): void {
            SessionManager.unlockRequested();
        }

        function isLocked(): bool {
            return SessionManager.locked;
        }

        target: "lock"
    }
}
