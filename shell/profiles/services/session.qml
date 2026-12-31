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

    // What ends or leaves the session, by name and in the order asked: [{ id, text, run }]. What this computer cannot is left out
    function offers(ids: var): var {
        const all = {
            lock: { text: Tr.tr("Lock"), run: () => root.lock() },
            switchUser: { text: Tr.tr("Switch user"), run: () => root.switchUser(), missing: !root.canSwitchUser },
            logout: { text: Tr.tr("Sign out"), run: () => root.logout() },
            suspend: { text: Tr.tr("Sleep"), run: () => root.suspend(), missing: !root.canSuspend },
            hibernate: { text: Tr.tr("Hibernate"), run: () => root.hibernate(), missing: !root.canHibernate },
            poweroff: { text: Tr.tr("Shut down"), run: () => root.poweroff() },
            reboot: { text: Tr.tr("Restart"), run: () => root.reboot() },
            password: { text: Tr.tr("Change a password"), run: () => root.changePassword() },
            taskManager: { text: Tr.tr("Task Manager"), run: () => root.execApp("taskManager") }
        };
        return ids.filter(id => !all[id].missing).map(id => ({ id: id, text: all[id].text, run: all[id].run }));
    }

    // The page of the style, else ours
    function changePassword() {
        root.openSettings(SettingsKit.pageIndex("sign-in-options") >= 0 ? "sign-in-options" : "accounts");
    }

    function logout() {
        SessionManager.logout();
    }

    function suspend() {
        Power.sleep("suspend", true);
    }

    function hibernate() {
        Power.sleep("hibernate", true);
    }

    function reboot() {
        SessionManager.reboot();
    }

    function poweroff() {
        SessionManager.poweroff();
    }

    function needsRootCopy(text: string): bool {
        return AppRun.needsRootCopy(text);
    }

    function rootCopy(): void {
        AppRun.rootCopy();
    }

    // Programs of their own, so that they open and stay when the shell is in trouble: modules/NAME/open
    readonly property var ownPrograms: ({ taskManager: "task-manager", diskManagement: "disk-management", services: "services", store: "store", explorer: "files" })

    function execApp(role) {
        const own = root.ownPrograms[role];
        if (own) {
            Quickshell.execDetached([`${Paths.modules}/${own}/open`]);
            return;
        }
        // sudo asks for the password in the terminal itself
        if (role === "adminTerminal") {
            AppRun.role("terminal", ["-e", "sh", "-c", "command -v sudo >/dev/null && exec sudo -i; exec su -"]);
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
        const at = root.findSettingsPage(page);
        return at < 0 && String(page ?? "").trim() !== "" ? 0 : at;
    }

    // -1 for a name that no page has
    function findSettingsPage(page) {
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
            notifications: "build",
            display: "monitor",
            "volume-mixer": "volume_up",
            region: "globe",
            "sign-in-options": "account_circle",
            "your-info": "account_circle",
            "move-in": "account_circle",
            gaming: "hard_drive",
            storage: "hard_drive",
            lights: "hard_drive",
            "special-keys": "hard_drive",
            backup: "healing",
            versions: "healing",
            temporary: "healing",
            "storage-sense": "healing",
            recovery: "update",
            "update-history": "update",
            battery: "coffee",
            personalization: "palette",
            background: "palette",
            colors: "palette",
            fonts: "palette",
            themes: "widgets",
            "lock-screen": "dock_to_bottom",
            "installed-apps": "apps",
            "default-apps": "apps",
            startup: "apps",
            vpn: "wifi",
            hotspot: "wifi",
            "add-device": "devices_other",
            controllers: "devices_other",
            "date-time": "globe",
            typing: "hard_drive",
            mouse: "hard_drive",
            touchpad: "hard_drive",
            printers: "hard_drive",
            "other-users": "account_circle",
            diagnostics: "shield",
            activity: "shield",
            "app-access": "shield",
            credentials: "shield",
            repair: "healing",
            about: "info",
            system: "info"
        };
        const named = PageRegistry.pages.findIndex(p => p.id === key);
        if (named >= 0)
            return named;
        const targetIcon = iconForKey[key] ?? key;
        const pictured = PageRegistry.pages.findIndex(p => p.icon === targetIcon);
        if (pictured >= 0)
            return pictured;
        for (let i = 0; i < PageRegistry.pages.length; i++) {
            if (String(PageRegistry.pages[i].category ?? "").toLowerCase() === key)
                return i;
        }
        return -1;
    }

    function openSettings(page) {
        WindowFactory.open(resolveSettingsPageIndex(page));
    }
}
