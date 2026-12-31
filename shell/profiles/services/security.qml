// SPDX-License-Identifier: GPL-3.0-or-later
// Protection of the computer: modes, tunnels, apps in compartments, checks. All decided by modules/security/security.py
// and its system part; this shows what they say and sends wishes. Reads again when the system part writes its state: no polling.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia.I18n
import Caelestia.Services
import qs.services

Scope {
    id: root

    // Name of the network, "" offline: a change may mean an unknown one
    property string place: ""
    readonly property bool locked: SessionManager.locked
    // The service that knows who records
    property var privacy: null
    // (title, filters, done): a file dialog, if the shell has one

    // As security.py status says it; empty before the first answer
    property var state: ({})
    readonly property bool ready: state.modes !== undefined
    // False when the module is not there
    property bool available: true
    // The system part, which the user installs once
    readonly property bool installed: Boolean(state.installed)
    readonly property bool outdated: Boolean(state.outdated)
    readonly property string mode: state.mode ?? ""
    readonly property var net: state.net ?? ({})
    readonly property var system: net.state ?? ({})
    readonly property var tunnels: net.tunnels ?? []
    readonly property var apps: (state.apps ?? []).filter(a => a.present || a.own)
    readonly property string tunnel: state.tunnel ?? ""
    readonly property string vault: state.vault ?? "none"
    readonly property var tools: state.tools ?? ({})
    readonly property bool busy: helper.busy || setup.running || secret.running
    property string error: ""
    // Seconds in which the last change still waits for "keep"; 0 when it does not
    property int left: 0
    // null: not asked yet
    property var checks: null
    property var leak: null
    property bool panicked: false

    // Something is not as it should be, in words
    readonly property string trouble: {
        if (!root.installed || root.mode === "")
            return "";
        if (root.net.error)
            return root.explain(root.net.error);
        if (root.net.holds === false)
            return Tr.tr("The rules of the firewall are not loaded.");
        if ((state.wrong ?? []).length > 0)
            return Tr.tr("Not everything is as this mode wants it. Choose it again.");
        return "";
    }

    // One of: "none" (never switched on), "open", "half", "full", "locked", "amber"
    readonly property string level: root.mode === "" ? "none" : root.trouble !== "" ? "amber" : ({ unprotected: "open", normal: "half", private: "full", strict: "locked" })[root.mode] ?? "half"

    // One sentence for the panel: what is true now
    readonly property string sentence: {
        if (!root.available)
            return Tr.tr("The security module is not here.");
        if (root.mode === "")
            return Tr.tr("No protection has been switched on yet.");
        if (root.trouble !== "")
            return root.trouble;
        const inside = root.apps.filter(a => a.goes !== "" && !a.lacks);
        const parts = [root.system.killswitch ? Tr.tr("Nothing leaves outside a tunnel.") : root.system.firewall ? Tr.tr("Nothing gets in that was not asked for.") : Tr.tr("Programs of the network can reach this computer.")];
        if (root.system.everything)
            parts.push(Tr.tr("Everything goes through %1.").arg(root.system.everything));
        else if (inside.length > 0)
            parts.push(Tr.tr("%1 apps go through a tunnel.").arg(inside.length));
        return parts.join(" ");
    }

    // [{ name, title, sub, icon }] in the order of the file. icon: names of Material Symbols, which every style maps
    readonly property var modes: (state.modes ?? []).map(m => Object.assign({ name: m, icon: "shield", title: m, sub: "" }, ({
                unprotected: { icon: "remove_moderator", title: Tr.tr("Unprotected"), sub: Tr.tr("Every app goes out directly. The settings of the computer stay as they are") },
                normal: { icon: "shield", title: Tr.tr("Normal"), sub: Tr.tr("Nothing gets in from outside. Each app goes the way chosen for it") },
                private: { icon: "vpn_lock", title: Tr.tr("Private"), sub: Tr.tr("Apps go through a tunnel, links open in the private browser") },
                strict: { icon: "shield_lock", title: Tr.tr("Strict"), sub: Tr.tr("Nothing leaves outside a tunnel, only Tor Browser browses, Bluetooth and sharing are off") }
            })[m]))
    readonly property var current: root.modes.find(m => m.name === root.mode) ?? null

    // Switches of the computer: [{ key, title, sub, on }]
    readonly property var switches: [
        { key: "firewall", title: Tr.tr("Block what comes in"), sub: Tr.tr("Only answers to what you asked for. Home networks may still reach your phone link and shared desk") },
        { key: "identity", title: Tr.tr("Look like a new device in every network"), sub: Tr.tr("Changing address of the network card, no computer name. From the next connection on") },
        { key: "model", title: Tr.tr("Hide make and model"), sub: Tr.tr("Programs cannot read which computer this is") },
        { key: "telemetry", title: Tr.tr("Ask programs not to report"), sub: Tr.tr("Many tools for developers respect it. After signing in again") },
        { key: "clock", title: Tr.tr("Keep the system clock in UTC"), sub: Tr.tr("It does not tell your country. The desktop keeps your time after signing in again") }
    ].map(s => Object.assign(s, { on: Boolean(root.system[s.key]) }))

    readonly property var dnsChoices: [
        { text: Tr.tr("That of the network"), value: "off" },
        { text: "Quad9", value: "quad9" },
        { text: Tr.tr("AdGuard, without advertising"), value: "adguard" },
        { text: "Cloudflare", value: "cloudflare" }
    ]
    readonly property string dns: root.system.dns || "off"

    // The whole computer: "off", the name of a tunnel, or "other" for the VPN of another program
    readonly property string everything: root.system.everything || (root.system.killswitch ? "other" : "off")
    readonly property var everythingChoices: [{ text: Tr.tr("No"), value: "off" }, ...root.tunnels.filter(t => t.name !== root.system.outer).map(t => ({ text: t.name, value: t.name })), { text: Tr.tr("The VPN of another program"), value: "other" }]
    readonly property var outerChoices: [{ text: Tr.tr("None"), value: "off" }, ...root.tunnels.filter(t => t.name !== root.system.everything).map(t => ({ text: t.name, value: t.name }))]
    readonly property var usable: root.tunnels.filter(t => t.name !== root.system.outer)
    readonly property var tunnelChoices: root.usable.map(t => ({ text: t.name, value: t.name }))
    // For one app; "" is as it was shipped
    readonly property var appChoices: [{ text: Tr.tr("Directly"), value: "-" }, { text: Tr.tr("The usual tunnel"), value: "*" }, ...root.tunnelChoices]

    // What this does not do: at the end of every page
    readonly property var limits: [
        Tr.tr("Whoever runs the tunnel sees your address and which servers you reach."),
        Tr.tr("An account you sign in to knows who you are, whatever the address."),
        Tr.tr("A harmful program on this computer can see what you see."),
        Tr.tr("Someone with this computer in their hands: only disk encryption helps, and only while it is off.")
    ]

    function wayOf(app: var): string {
        if (app.blocked)
            return Tr.tr("Closed in this mode");
        if (app.lacks)
            return app.goes ? Tr.tr("There is no tunnel %1 yet, so it does not open").arg(app.goes) : Tr.tr("Needs a tunnel, so it does not open yet");
        const way = app.goes ? Tr.tr("Through %1").arg(app.goes) : root.system.everything ? Tr.tr("Through %1").arg(root.system.everything) : Tr.tr("Directly");
        return [way, app.memory ? Tr.tr("forgets everything when closed") : "", app.isolated ? Tr.tr("does not see your files") : ""].filter(Boolean).join(" · ");
    }

    function wayOfTunnel(t: var): string {
        return [t.provider, !t.up ? Tr.tr("Opens by itself with the first app") : !t.answers ? Tr.tr("Gives no answer") : t.users > 0 ? Tr.tr("In use") : Tr.tr("Connected")].filter(Boolean).join(" · ");
    }

    // A word of security.py, or the text of a program
    function explain(word: string): string {
        if (word.startsWith("missing:"))
            return Tr.tr("%1 is not installed.").arg(word.slice(8));
        if (word.startsWith("clean:"))
            return Tr.tr("These could not be cleaned: %1").arg(word.slice(6));
        return ({
                setup: Tr.tr("Set up the system part first."),
                cancelled: "",
                tunnel: Tr.tr("There is no tunnel yet. Add one first."),
                only: Tr.tr("This mode only allows the strict browser."),
                name: Tr.tr("A short name: small letters, numbers and -, a letter first."),
                taken: Tr.tr("There is already one with this name."),
                file: Tr.tr("The file could not be read."),
                offline: Tr.tr("There is no network now."),
                password: Tr.tr("The password is incorrect."),
                short: Tr.tr("At least 8 characters."),
                busy: Tr.tr("A program still uses a file in it.")
            })[word] ?? word;
    }

    function act(args: var, then: var): void {
        root.error = "";
        helper.call(args, said => {
            root.error = said.ok ? "" : root.explain(said.error);
            root.load();
            then?.(said);
        }, null);
    }

    function load(): void {
        helper.call(["status"], said => {
            root.available = said.ok || said.error !== "No answer";
            if (!said.ok)
                return;
            root.state = said;
            root.count();
        }, null);
    }

    // For a page or a panel that opens: also how the tunnels are at this moment
    function refresh(): void {
        if (root.installed)
            helper.call(["refresh"], () => root.load(), null);
        else
            root.load();
    }

    function setMode(name: string): void {
        root.act(["mode", name], null);
    }

    function setSystem(key: string, value: var): void {
        root.act(["system", key, value === true ? "on" : value === false ? "off" : String(value)], null);
    }

    function setApp(id: string, key: string, value: var): void {
        root.act(["app", id, key, value === true ? "on" : value === false ? "off" : String(value)], null);
    }

    function setOption(key: string, value: var): void {
        root.act(["option", key, value === true ? "on" : value === false ? "off" : typeof value === "string" ? value : JSON.stringify(value)], null);
    }

    function trust(on: bool): void {
        root.act(["trust", on ? "on" : "off"], null);
    }

    function keep(): void {
        root.act(["keep"], null);
    }

    function back(): void {
        root.act(["back"], null);
    }

    function addTunnel(name: string, file: string): void {
        root.act(["tunnel-add", name, file], null);
    }

    function pickTunnel(name: string): void {
        NetworkSignIn.pick(Tr.tr("The WireGuard file of your provider"), ["conf"], file => root.addTunnel(name, String(file)));
    }

    function removeTunnel(name: string): void {
        root.act(["tunnel-remove", name], null);
    }

    function freeTunnel(): void {
        root.act(["tunnel-free"], null);
    }

    function addApp(kind: string, name: string): void {
        root.act(["add", kind, name], null);
    }

    function forgetApp(id: string): void {
        root.act(["forget", id], null);
    }

    // These live as long as the app does, so they do not go through the queue
    function open(id: string): void {
        const app = root.apps.find(a => a.id === id);
        // Not a link of another program: started from the desktop itself
        Quickshell.execDetached({ command: ["python3", root.program, "open", id], environment: { MUDA_COMPARTMENT: null, MUDA_ANSWER: null } });
        if (app)
            later.restart();
    }

    function closeApp(id: string): void {
        root.act(["close", id], null);
    }

    function signIn(minutes: int): void {
        Quickshell.execDetached(["python3", root.program, "portal", String(minutes)]);
    }

    function check(): void {
        root.checks = null;
        helper.call(["check"], said => root.checks = said.items ?? [], null);
    }

    function testLeak(name: string): void {
        root.leak = { waiting: true };
        root.act(["leaktest", name], said => root.leak = said.ok ? said : null);
    }

    function clean(files: var): void {
        root.act(["clean", ...files], null);
    }

    function pickClean(): void {
        NetworkSignIn.pick(Tr.tr("A file to copy without hidden data"), [], file => root.clean([String(file)]));
    }

    // "camera", "microphone" or "screen": whoever uses it now loses it
    function cut(kind: string): void {
        root.act(["cut", kind], () => root.privacy?.look());
    }

    // Programs that record now: [{ kind, app }]
    readonly property var recording: (root.privacy?.using ?? []).map(u => ({ kind: u.kind, app: u.app }))

    function setVault(verb: string, password: string): void {
        if (secret.running)
            return;
        root.error = "";
        secret.word = password;
        secret.command = ["python3", root.program, "vault", verb];
        secret.running = true;
    }

    // Closes the private apps, the vault and the network; once more brings the network back
    function panic(): void {
        root.panicked = !root.panicked;
        root.act([root.panicked ? "panic" : "calm"], null);
    }

    function install(): void {
        root.error = "";
        setup.command = ["pkexec", `${root.folder}/system/setup`, "install"];
        setup.running = true;
    }

    function uninstall(): void {
        root.error = "";
        setup.command = ["pkexec", `${root.folder}/system/setup`, "remove"];
        setup.running = true;
    }

    function verdict(l: var): string {
        return ({
                good: Tr.tr("Good: the tunnel shows another address"),
                leak: Tr.tr("Leak: the tunnel shows your own address"),
                dns: Tr.tr("Names are looked up outside the tunnel"),
                unknown: Tr.tr("No answer through the tunnel")
            })[l?.verdict] ?? "";
    }

    function checkText(c: var): var {
        const d = c.detail;
        return ({
                firewall: { title: Tr.tr("Firewall"), sub: c.good ? d ? Tr.tr("%1 is on").arg(d) : Tr.tr("Nothing gets in that was not asked for") : Tr.tr("Off. Switch on “Block what comes in”") },
                ports: { title: Tr.tr("Programs that wait for others"), sub: d === "" ? Tr.tr("None") : c.good ? Tr.tr("Behind the firewall: %1").arg(d) : Tr.tr("The network can reach: %1").arg(d) },
                disk: { title: Tr.tr("Disk encryption"), sub: c.good ? Tr.tr("On") : c.good === null ? Tr.tr("Could not be read") : Tr.tr("Off: whoever has the disk can read it. It can only be chosen when the system is installed") },
                boot: { title: Tr.tr("Secure Boot"), sub: c.good ? Tr.tr("On") : c.good === null ? Tr.tr("This computer does not have it") : Tr.tr("Off: another system could start before yours") },
                holes: { title: Tr.tr("Updates against known holes"), sub: c.good ? Tr.tr("None is waiting") : c.good === null ? Tr.tr("Could not be read") : Tr.tr("Update these: %1").arg(d) },
                restart: { title: Tr.tr("Running system"), sub: c.good ? Tr.tr("The one that is installed") : Tr.tr("It was updated: restart the computer") },
                ssh: { title: Tr.tr("Remote sign-in (SSH)"), sub: Tr.tr("On. Switch it off if you do not use it") },
                watch: { title: Tr.tr("Which program talks to whom"), sub: Tr.tr("%1 watches it").arg(d) },
                dns: { title: Tr.tr("Encrypted names (DNS)"), sub: c.good ? Tr.tr("On") : Tr.tr("Off: the network sees which sites you look up") }
            })[c.id] ?? { title: c.id, sub: d };
    }

    readonly property string folder: `${String(Quickshell.env("MUDA_MODULES_ROOT") || "") || Quickshell.shellPath("../modules")}/security`
    readonly property string program: `${root.folder}/security.py`

    function count(): void {
        root.left = Math.max(0, Math.round((root.net.until ?? 0) - Date.now() / 1000));
        // Its message may lie in the centre for long: the next change needs its own
        if (root.left === 0)
            question.running = false;
        else if (!question.running)
            question.ask();
    }

    // Everybody has to see this one: without an answer the change goes away
    Process {
        id: question

        function ask(): void {
            command = ["notify-send", "-a", Tr.tr("Security"), "-u", "critical", "-t", String(root.left * 1000), "-i", "security-high", "-A", `keep=${Tr.tr("Keep")}`, "-A", `back=${Tr.tr("Undo")}`, "--", Tr.tr("Does the internet still work?"), Tr.tr("Without an answer the change is undone in %1 seconds.").arg(root.left)];
            running = true;
        }

        stdout: SplitParser {
            onRead: text => {
                if (text.trim() === "keep" && root.left > 0)
                    root.keep();
                else if (text.trim() === "back" && root.left > 0)
                    root.back();
            }
        }
    }

    Timer {
        interval: 1000
        repeat: true
        running: root.left > 0
        onTriggered: {
            root.left -= 1;
            if (root.left === 0)
                later.restart();
        }
    }

    Timer {
        id: later

        interval: 3000
        onTriggered: root.load()
    }

    Process {
        id: setup

        stderr: StdioCollector {
            id: setupError
        }
        onExited: code => { // qmllint disable signal-handler-parameters
            root.error = code === 0 || code === 126 || code === 127 ? "" : setupError.text.trim().split("\n").pop();
            written.reload();
            root.load();
        }
    }

    // The password of the vault: over stdin, never kept
    Process {
        id: secret

        property string word: ""

        stdinEnabled: true
        onStarted: {
            write(word + "\n");
            word = "";
        }
        stdout: SplitParser {
            onRead: text => {
                const said = JSON.parse(text);
                root.error = said.ok ? "" : root.explain(said.error);
            }
        }
        onExited: root.load() // qmllint disable signal-handler-parameters
    }

    onLockedChanged: {
        if (root.locked && root.vault === "open")
            root.setVault("close", "");
    }

    // An unknown network: is it a home? Asked once for each
    onPlaceChanged: {
        if (root.place !== "" && root.installed && root.mode !== "")
            helper.call(["network"], said => {
                if (said.raised)
                    root.load();
                if (said.ok && said.unknown)
                    stranger.ask(said.name);
            }, null);
    }

    Process {
        id: stranger

        function ask(name: string): void {
            const clean = name.replace(/&/g, "&amp;").replace(/</g, "&lt;");
            running = false;
            command = ["notify-send", "-a", Tr.tr("Security"), "-i", "network-wireless", "-A", `home=${Tr.tr("Yes, home")}`, "-A", `other=${Tr.tr("No")}`, "--", Tr.tr("Is this a home network?"), Tr.tr("%1. In a home network your phone and your other computers may reach this one.").arg(clean)];
            running = true;
        }

        stdout: SplitParser {
            onRead: text => {
                if (["home", "other"].includes(text.trim()))
                    root.trust(text.trim() === "home");
            }
        }
    }

    // While the screen is shared, chosen windows are black for the others. The rules are gone when Hyprland reads its config again
    readonly property var sharing: state.sharing ?? []

    function hideWindows(): void {
        for (const c of root.sharing)
            Quickshell.execDetached(["hyprctl", "eval", `hl.window_rule({ match = { class = ${JSON.stringify(`^(${c.replace(/[.]/g, "\\.")})$`)} }, no_screen_share = true })`]);
    }

    onSharingChanged: root.hideWindows()

    FileView {
        id: written

        path: "/run/muda-net/status.json"
        watchChanges: true
        printErrors: false
        onFileChanged: {
            reload();
            root.load();
        }
    }

    HelperProcess {
        id: helper

        script: `file://${root.program}`
    }

    Component.onCompleted: root.load()
}
