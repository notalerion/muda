import QtQuick
import Quickshell
import Quickshell.Io

// Engine owns WlSessionLock and PAM. Parts can only request lock or submit a password
// via authenticate(password); locked/busy/error are readonly and there is no unlock().
Scope {
    id: root

    FileView {
        id: lockFlagView

        property bool failed: false

        preload: false
        blockLoading: true
        blockAllReads: true
        printErrors: false
        onLoadFailed: failed = true
        onLoaded: failed = false
    }

    // Private writable state owned by the engine; parts only see readonly properties on services.session.
    QtObject {
        id: sessionState

        property bool locked: false
        property bool busy: false
        property string error: ""
    }

    readonly property bool locked: sessionState.locked
    property bool canSuspend: true
    property bool canHibernate: true
    readonly property bool busy: sessionState.busy
    readonly property string error: sessionState.error

    function syncTestLock() {
        const flagPath = String(Quickshell.env("MUDA_TEST_LOCK_FILE") || "");
        if (flagPath === "")
            return;
        lockFlagView.failed = false;
        lockFlagView.path = flagPath;
        lockFlagView.reload();
        const raw = lockFlagView.text();
        if (!lockFlagView.failed)
            sessionState.locked = raw.trim() === "1";
    }

    function lock() {
        console.info("[services.session] lock stub (never activates real WlSessionLock)");
    }

    function authenticate(password) {
        sessionState.error = "";
        sessionState.busy = true;
        sessionState.error = "prototype stub: only PAM unlocks a real session";
        sessionState.busy = false;
    }

    readonly property bool canSwitchUser: true

    function switchUser() {
        console.info("[services.session] switch user stub");
    }

    function changePassword() {
        console.info("[services.session] change password stub");
    }

    function logout() {
        console.info("[services.session] logout stub");
    }

    function suspend() {
        console.info("[services.session] suspend stub");
    }

    function hibernate() {
        console.info("[services.session] hibernate stub");
    }

    function reboot() {
        console.info("[services.session] reboot stub");
    }

    function poweroff() {
        console.info("[services.session] poweroff stub");
    }

    function execApp(role) {
        console.info(`[services.session] execApp stub: ${role}`);
    }

    function openSettings(page) {
        console.info(`[services.session] openSettings stub: ${page ?? ""}`);
    }
}
