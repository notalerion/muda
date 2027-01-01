pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import Caelestia.Services
import qs.services

Scope {
    Component.onCompleted: {
        if (SessionManager.locked)
            lock.locked = true;
        Hypr.extras.batchRequest(["j/getoption misc:allow_session_lock_restore", "j/locked"], (allowRestore, locked) => {
            if (allowRestore.bool && locked.locked)
                SessionManager.lockRequested();
        });
    }

    WlSessionLock {
        id: lock

        signal unlock

        onSecureChanged: {
            SessionManager.locked = secure;
            SessionManager.secure = secure;
        }

        LockSurface {
            lock: lock
            pam: pam
        }
    }

    Pam {
        id: pam

        lock: lock
    }

    Connections {
        function onLockRequested(): void {
            const cover = () => {
                lock.locked = true;
                Qt.callLater(() => SessionManager.locked = lock.locked);
            };
            try {
                Recording.afterCapture(cover);
            } catch (error) {
                console.warn(`lock: ${error}`);
                cover();
            }
        }

        function onUnlockRequested(): void {
            if (lock.locked)
                lock.unlock();
        }

        target: SessionManager
    }

    Loader {
        asynchronous: true
        active: true
        onLoaded: active = false

        // Force a load of a screencopy so the one in the lock works
        // My guess is the ICC backend loads async on first request, which if the lock is
        // the first request it fails to capture (because it's async and the compositor
        // refuses capture when locked)
        sourceComponent: ScreencopyView {
            captureSource: Quickshell.screens[0]
        }
    }
}
