pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia.Config
import Caelestia.I18n
import Caelestia.Services
import qs.modules.nexus
import qs.services
import qs.utils

// Engine owns WlSessionLock and PAM. locked/busy/error are readonly and there is no unlock().
QtObject {
    id: root

    property var lockHost: null

    readonly property bool locked: SessionManager.locked
    readonly property bool canSuspend: Power.canSuspend
    readonly property bool canHibernate: Power.canHibernate
    readonly property bool busy: root.lockHost ? Boolean(root.lockHost.pamBusy) : false
    readonly property string error: root.lockHost ? String(root.lockHost.pamError || "") : ""

    function lock() {
        SessionManager.lockRequested();
    }

    function authenticate(password) {
        if (root.lockHost && root.lockHost.authenticate)
            root.lockHost.authenticate(String(password ?? ""));
    }

    // The sign-in screen of the display manager. Only with a lock: this session stays open behind it
    property bool greeterThere: false
    readonly property bool canSwitchUser: root.greeterThere && GlobalConfig.lock.enabled
    property bool switchWanted: false

    readonly property list<QtObject> switching: [
        Process {
            running: true
            command: ["busctl", "--system", "get-property", "org.freedesktop.DisplayManager", "/org/freedesktop/DisplayManager/Seat0", "org.freedesktop.DisplayManager.Seat", "CanSwitch"]
            stdout: StdioCollector {
                onStreamFinished: root.greeterThere = text.trim() === "b true"
            }
        },
        Timer {
            interval: 5000
            running: root.switchWanted
            onTriggered: root.switchWanted = false
        }
    ]

    onLockedChanged: root.goToGreeter()

    function goToGreeter() {
        if (!root.switchWanted || !root.locked)
            return;
        root.switchWanted = false;
        Quickshell.execDetached(["busctl", "--system", "call", "org.freedesktop.DisplayManager", "/org/freedesktop/DisplayManager/Seat0", "org.freedesktop.DisplayManager.Seat", "SwitchToGreeter"]);
    }

    function switchUser() {
        if (!root.canSwitchUser)
            return;
        root.switchWanted = true;
        if (root.locked)
            root.goToGreeter();
        else
            root.lock();
    }

    // passwd asks for the old and the new one itself; the shell never sees them
    function changePassword() {
        AppRun.role("terminal", ["-e", "sh", "-c", 'passwd; printf "\\n%s" "$1"; read -r _', "sh", Tr.tr("Press Enter to close")]);
    }

    function logout() {
        SessionManager.logout();
    }

    function suspend() {
        SessionManager.suspend();
    }

    function hibernate() {
        SessionManager.hibernate();
    }

    function reboot() {
        SessionManager.reboot();
    }

    function poweroff() {
        SessionManager.poweroff();
    }

    function execApp(role) {
        // A program of its own, so that it opens and stays when the shell is in trouble
        if (role === "taskManager") {
            const modules = String(Quickshell.env("MUDA_MODULES_ROOT") || "") || Quickshell.shellPath("../modules");
            Quickshell.execDetached([`${modules}/task-manager/open`]);
            return;
        }
        // sudo asks for the password in the terminal itself
        if (role === "adminTerminal") {
            AppRun.role("terminal", ["-e", "sh", "-c", "command -v sudo >/dev/null && exec sudo -i; exec su -"]);
            return;
        }
        if (role === "diskManagement") {
            AppRun.start(["sh", "-c", 'for p in partitionmanager gnome-disks gparted; do command -v $p >/dev/null && exec $p; done; exec notify-send "$1" "$2"', "sh", Tr.tr("Disk Management"), Tr.tr("This needs one of these programs: partitionmanager, gnome-disk-utility or gparted")], "");
            return;
        }
        if (role === "settings") {
            openSettings("");
            return;
        }
        AppRun.role(String(role ?? ""), []);
    }

    // Match against untranslated PageRegistry icon/id/category so every locale resolves cleanly.
    function resolveSettingsPageIndex(page) {
        if (typeof page === "number" && isFinite(page))
            return Math.max(0, Math.min(PageRegistry.pages.length - 1, Math.floor(page)));
        const key = String(page ?? "").trim().toLowerCase();
        if (key === "")
            return -1;
        const own = SettingsKit.pageIndex(key);
        if (own >= 0)
            return own;
        const numeric = Number(key);
        if (Number.isFinite(numeric))
            return Math.max(0, Math.min(PageRegistry.pages.length - 1, Math.floor(numeric)));
        const iconForKey = {
            appearance: "palette",
            wallpaper: "palette",
            styles: "palette",
            network: "wifi",
            wifi: "wifi",
            bluetooth: "devices_other",
            devices: "devices_other",
            audio: "volume_up",
            sound: "volume_up",
            updates: "update",
            plugins: "extension",
            panels: "dock_to_bottom",
            taskbar: "dock_to_bottom",
            apps: "apps",
            services: "build",
            language: "globe",
            time: "globe",
            power: "build",
            notifications: "build",
            display: "build", // Services has the displays in Caelestia's own settings
            "volume-mixer": "volume_up",
            region: "globe",
            about: "info",
            system: "info"
        };
        const targetIcon = iconForKey[key] ?? key;
        for (let i = 0; i < PageRegistry.pages.length; i++) {
            const p = PageRegistry.pages[i];
            if (p.id && String(p.id).toLowerCase() === key)
                return i;
            if (String(p.icon ?? "").toLowerCase() === targetIcon)
                return i;
        }
        for (let i = 0; i < PageRegistry.pages.length; i++) {
            if (String(PageRegistry.pages[i].category ?? "").toLowerCase() === key)
                return i;
        }
        return 0;
    }

    function openSettings(page) {
        WindowFactory.create(null, { initialPage: resolveSettingsPageIndex(page) });
    }
}
