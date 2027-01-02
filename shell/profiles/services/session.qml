pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia.Models
import Caelestia.Config
import Caelestia.I18n
import Caelestia.Services
import qs.modules.nexus
import qs.pieces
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

    readonly property bool keyAsks: Boolean(root.lockHost?.keyAsks)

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

    readonly property bool covered: SessionManager.secure
    onCoveredChanged: root.goToGreeter()

    function goToGreeter() {
        if (!root.switchWanted || !root.covered)
            return;
        root.switchWanted = false;
        Quickshell.execDetached(["busctl", "--system", "call", "org.freedesktop.DisplayManager", "/org/freedesktop/DisplayManager/Seat0", "org.freedesktop.DisplayManager.Seat", "SwitchToGreeter"]);
    }

    function switchUser() {
        if (!root.canSwitchUser)
            return;
        root.switchWanted = true;
        if (root.covered)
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
            screenOff: { text: Tr.tr("Screen off"), run: () => root.screenOff() },
            hibernate: { text: Tr.tr("Hibernate"), run: () => root.hibernate(), missing: !root.canHibernate },
            poweroff: { text: Tr.tr("Shut down"), run: () => root.poweroff() },
            reboot: { text: Tr.tr("Restart"), run: () => root.reboot() },
            password: { text: Tr.tr("Change a password"), run: () => root.changePassword() },
            taskManager: { text: Tr.tr("Task Manager"), run: () => root.execApp("taskManager") }
        };
        return [].concat(...ids.filter(id => !all[id].missing).map(id => [{ id: id, text: all[id].text, run: all[id].run }, ...(id === "reboot" ? root.otherSystems : [])]));
    }

    // One restart into each other system of this computer: [{ id: "rebootInto", system, name, text, run }]. They follow "reboot" in offers()
    readonly property var otherSystems: OtherSystems.list.map(s => ({
        id: "rebootInto",
        system: s.id,
        name: s.name,
        text: Tr.tr("Restart into %1").arg(s.name),
        run: () => root.rebootInto(s.id)
    }))

    function findOtherSystems(words: string): var {
        return words.trim().length < 2 ? [] : Find.findBeginning(root.otherSystems, words, o => o.text).map(o => Object.assign({}, o, { run: () => OtherSystems.check(o.system, () => Leaving.askInto(o.system)) }));
    }

    function rebootInto(id: string): void {
        OtherSystems.check(id, () => Leaving.leave("reboot", true, id));
    }

    function changePassword() {
        root.openSettings("sign-in-options");
    }

    function logout() {
        Leaving.leave("logout");
    }

    function suspend() {
        Power.sleep("suspend", true);
    }

    function screenOff() {
        Power.act("screenOff", true);
    }

    function hibernate() {
        Power.sleep("hibernate", true);
    }

    function reboot() {
        Leaving.leave("reboot");
    }

    function poweroff() {
        Leaving.leave("poweroff");
    }

    function needsRootCopy(text: string): bool {
        return AppRun.needsRootCopy(text);
    }

    function rootCopy(): void {
        AppRun.rootCopy();
    }

    // Programs of their own, so that they open and stay when the shell is in trouble: modules/NAME/open
    readonly property var ownPrograms: ({ taskManager: "task-manager", diskManagement: "disk-management", services: "services", traffic: "traffic", store: "store", explorer: "files", dolphin: "files" })

    function execApp(role) {
        const own = root.ownPrograms[role];
        if (own) {
            const command = [`${Paths.modules}/${own}/open`, ...(role === "dolphin" ? ["--dolphin"] : [])];
            const entry = ProgramFiles.byId(own === "files" ? "org.kde.dolphin" : `muda-${own}`);
            if (entry)
                Starting.run(entry.id, entry.name, { command: command, anyWindow: true });
            else
                Quickshell.execDetached(command);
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

    function openSettings(page) {
        WindowFactory.openPage(page);
    }

    function openProgram(id: string): void {
        WindowFactory.openPage("app-details", ProgramFiles.byId(id));
    }
}
