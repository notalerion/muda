pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Caelestia.Config
import Caelestia.Scheme
import qs.modules.nexus
import qs.services
import qs.utils

// Bridges the profile system into Caelestia's shell.
// When no profile is active (MUDA_PROFILE unset and switchTo not called), nothing is loaded
// and Caelestia runs identically to before.
Scope {
    id: root

    readonly property bool active: manager.active
    readonly property var activeSlotNames: !manager.active
        ? []
        : (manager.switchState === "ready" || root.readySlotNames.length > 0 ? manager.activeSlotNames : root.readySlotNames)
    readonly property alias wantsUptime: shellServices.wantsUptime
    readonly property alias moduleManager: moduleManager

    property var readySlotNames: []
    property string deferredOutsideName: ""
    property string deferredOutsideFallback: ""
    property bool hasDeferredOutside: false

    property var pendingThemeTask: null
    property var runningThemeTask: null

    // For the settings app: list() again whenever listRevision changes
    readonly property alias listRevision: manager.listRevision
    readonly property string choiceFile: `${manager.userRoot}/profile`
    property var pendingChoice: null // null: nobody has chosen, a style that fails is not a choice

    function list(): var {
        return manager.list();
    }

    // What the user chooses is kept for the next login, once it works
    function choose(name: string): string {
        const wanted = manager.isPlain(name) ? "" : name;
        pendingChoice = wanted;
        const result = manager.switchProfile(name);
        if (JSON.parse(result).ok)
            saveChoice();
        else
            pendingChoice = null;
        return result;
    }

    function saveChoice(): void {
        if (pendingChoice === null)
            return;
        const works = manager.currentProfile === pendingChoice && (pendingChoice === "" || manager.switchState === "ready");
        if (works && String(choiceStore.text()).trim() !== pendingChoice)
            choiceStore.setText(`${pendingChoice}\n`);
    }

    FileView {
        id: modeStore

        path: `${manager.userRoot}/mode`
        blockLoading: true
        printErrors: false
    }

    FileView {
        id: choiceStore

        path: root.choiceFile
        blockLoading: true
        printErrors: false
    }

    Connections {
        target: manager

        function onSwitchStateChanged(): void {
            if (manager.switchState === "ready") {
                root.readySlotNames = manager.activeSlotNames;
                if (root.hasDeferredOutside) {
                    const nextName = root.deferredOutsideName;
                    const nextFallback = root.deferredOutsideFallback;
                    root.hasDeferredOutside = false;
                    root.applyOutside(nextName, nextFallback);
                }
                root.saveChoice();
            } else if (manager.switchState === "idle" && !manager.active) {
                root.readySlotNames = [];
                root.hasDeferredOutside = false;
            }
        }
    }

    function providesSlot(slotName) {
        return manager.providesSlot(slotName);
    }

    function resolveUserStylesDir() {
        const userDir = String(Quickshell.env("MUDA_USER_DIR") || "").trim();
        if (userDir !== "")
            return `${userDir.replace(/\/+$/, "")}/styles`;
        const xdg = String(Quickshell.env("XDG_CONFIG_HOME") || "").trim();
        if (xdg !== "")
            return `${xdg.replace(/\/+$/, "")}/muda/styles`;
        const home = String(Quickshell.env("HOME") || "").trim();
        return home !== "" ? `${home.replace(/\/+$/, "")}/.config/muda/styles` : "";
    }

    function syncSettingsKit(name, fallback) {
        const candidates = [];
        const addCandidate = s => {
            const clean = String(s ?? "").trim();
            if (clean !== "" && manager.isSafeName(clean) && !candidates.includes(clean))
                candidates.push(clean);
        };
        addCandidate(name);
        addCandidate(fallback);

        const roots = [];
        const userStyles = resolveUserStylesDir();
        if (userStyles !== "")
            roots.push(userStyles);
        const shippedRoot = manager.resolveProfilesRoot();
        if (shippedRoot !== "")
            roots.push(`${shippedRoot}/styles`);

        const mergedTokens = Object.assign({}, manager.currentSpec?.tokens ?? ({}), {
            mode: shellServices.profile.mode
        });

        for (let i = 0; i < candidates.length; i++) {
            const style = candidates[i];
            for (let j = 0; j < roots.length; j++) {
                const dir = `${roots[j]}/${style}/settings`;
                if (manager.readFileSync(`${dir}/Kit.qml`).ok) {
                    SettingsKit.apply(style, `file://${dir}`, mergedTokens);
                    return;
                }
            }
        }
        SettingsKit.reset();
    }

    function resolveThemeScript() {
        const envPath = String(Quickshell.env("MUDA_THEMES_SCRIPT") || "").trim();
        if (envPath !== "")
            return envPath;
        const candidates = [
            Quickshell.shellPath("../themes/apply.py"),
            Quickshell.shellPath("themes/apply.py")
        ];
        for (let i = 0; i < candidates.length; i++) {
            if (manager.readFileSync(candidates[i]).ok)
                return candidates[i];
        }
        return "";
    }

    function hasActiveNonDefaultTheme() {
        const xdgState = String(Quickshell.env("XDG_STATE_HOME") || "").trim();
        const home = String(Quickshell.env("HOME") || "").trim();
        const stateBase = xdgState !== "" ? xdgState : (home !== "" ? `${home}/.local/state` : "");
        if (stateBase === "")
            return false;
        const res = manager.readFileSync(`${stateBase}/muda/theme-state.json`);
        if (!res.ok)
            return false;
        try {
            const parsed = JSON.parse(res.text || "{}");
            return Boolean(parsed && typeof parsed.active === "string" && parsed.active !== "" && parsed.active !== "default");
        } catch (e) {
            return false;
        }
    }

    function enqueueThemeTask(task) {
        pendingThemeTask = task;
        if (!themeProc.running)
            startNextThemeTask();
    }

    function startNextThemeTask() {
        if (themeProc.running || !pendingThemeTask)
            return;
        const script = resolveThemeScript();
        if (script === "") {
            pendingThemeTask = null;
            return;
        }
        const task = pendingThemeTask;
        pendingThemeTask = null;
        runningThemeTask = task;

        let cmd;
        if (task.action === "reset" || task.action === "colours") {
            cmd = ["python3", script, "apply", "default"];
        } else {
            cmd = ["python3", script, "apply", task.name, "--mode", task.mode || "dark"];
            if (task.fallback && task.fallback !== "") {
                cmd.push("--fallback");
                cmd.push(task.fallback);
            }
            if (task.accent)
                cmd.push("--accent", task.accent);
            if (root.stylePointers.length > 0)
                cmd.push("--pointer", [task.name, ...root.stylePointers].join(","));
            if (task.tint > 0)
                cmd.push("--tint", String(task.tint), "--hue", task.hue);
        }
        themeProc.command = cmd;
        themeProc.running = true;
    }

    Process {
        id: themeProc

        onExited: code => {
            const finished = root.runningThemeTask;
            root.runningThemeTask = null;
            if (code !== 0) {
                console.warn(`[profiles] themes/apply.py exited with code ${code}`);
            } else if (finished && (finished.action === "reset" || finished.name === "default")) {
                // Re-apply Caelestia's active color scheme so gtk.css and qtengine pick up
                // any wallpaper/scheme changes made while the profile owned GTK/Qt.
                Colours.setScheme(Colours.scheme, Colours.flavour, true);
            }
            if (root.pendingThemeTask)
                root.startNextThemeTask();
        }
    }

    Services {
        id: shellServices

        active: manager.active
        hasPolkitSlot: manager.active && manager.activeSlotNames.includes("polkit")
        lockHost: lockHostLoader.item
        modules: moduleManager
        tokens: manager.currentSpec?.tokens ?? ({})
    }

    Binding {
        target: shellServices.accent
        property: "shipped"
        value: manager.currentSpec?.shippedAccent ?? ""
    }

    Binding {
        target: SettingsKit
        property: "services"
        value: shellServices
    }

    Connections {
        target: shellServices.profile

        function onModeChangedByUser(nextMode: string): void {
            modeStore.setText(`${nextMode}\n`);
            if (!manager.active)
                return;
            manager.refreshTokens();
            const fallback = manager.currentSpec ? (manager.currentSpec.parentName || "") : "";
            root.syncSettingsKit(manager.currentProfile, fallback);
            root.applyOutside(manager.currentProfile, fallback);
        }
    }

    function luaGlass(glass: var): string {
        const plain = v => typeof v === "string" ? Hypr.luaString(v) : String(v);
        return ["blur", "clear", "softness", "fade", "corners", "border", "shadow"].map(k => `, ${k} = ${plain(glass[k])}`).join("");
    }

    // Modules, window frames and app themes: what is outside the shell
    function applyOutside(name: string, fallback: string): void {
        const mode = shellServices.profile.mode;
        const accent = shellServices.accent;
        moduleManager.reapplyAll(name, mode, manager.currentSpec?.tokens ?? ({}));
        const look = `{ mode = ${Hypr.luaString(mode)}, accent = ${Hypr.luaString(accent.value)}, accent_frame = ${accent.onFrames}, tint = ${accent.tint}, ramp = ${Hypr.luaString(accent.ramp)}${root.luaGlass(accent.glass)} }`;
        Hypr.extras.message(`eval require("hyprland.profiles").apply(${Hypr.luaString(name)}, ${fallback ? Hypr.luaString(fallback) : "nil"}, ${look})`);
        root.enqueueThemeTask({
            action: "apply",
            name: name,
            mode: mode,
            fallback: fallback,
            accent: accent.changed ? accent.value : "",
            tint: accent.programs ? accent.tint : 0,
            hue: accent.value
        });
    }

    Connections {
        target: shellServices.wallpaper

        function onPickerAsked(): void {
            shellBus.open("wallpaper", Hypr.focusedMonitor?.name ?? "");
        }
    }

    Connections {
        target: shellServices.accent

        function onEdited(): void {
            if (!manager.active)
                return;
            manager.refreshTokens();
            SettingsKit.updateTokens(Object.assign({}, manager.currentSpec?.tokens ?? ({}), {
                mode: shellServices.profile.mode
            }));
            outside.restart();
        }

        function onPreviewed(): void {
            if (!manager.active)
                return;
            manager.refreshTokens();
            SettingsKit.updateTokens(Object.assign({}, manager.currentSpec?.tokens ?? ({}), {
                mode: shellServices.profile.mode
            }));
        }
    }

    // The pointer too, and "default" is no profile here but the lack of one. At the start both pass by in a moment
    readonly property string wornStyle: manager.active ? manager.currentProfile : "default"
    onWornStyleChanged: pointerSoon.restart()
    readonly property var stylePointers: manager.active ? [].concat(manager.currentSpec?.tokens?.pointer ?? []).map(String) : []

    Timer {
        id: pointerSoon

        interval: 700
        running: true
        onTriggered: shellServices.access.wear(root.wornStyle, manager.active ? manager.currentSpec?.parentName ?? "" : "", root.stylePointers)
    }

    // The fonts of programs are part of their theme
    Connections {
        target: shellServices.access

        function onFontsEdited(): void {
            outside.restart();
        }
    }

    // Trying one colour after the other must not start all the programs each time
    Timer {
        id: outside

        interval: 400
        onTriggered: {
            if (manager.active)
                root.applyOutside(manager.currentProfile, manager.currentSpec?.parentName || "");
        }
    }

    Timer {
        id: shellColours

        interval: 1000
        onTriggered: {
            if (!manager.active && !root.pendingThemeTask)
                root.enqueueThemeTask({ action: "colours" });
        }
    }

    Connections {
        target: shellServices

        function onProgramModeChanged(): void {
            if (!manager.active)
                moduleManager.reapplyAll("default", shellServices.programMode, ({}));
        }
    }

    Connections {
        target: manager.active ? null : Colours.palette

        function onChanged(): void {
            shellColours.restart();
        }
    }

    // Bridge Hyprland custom socket2 events (snap previews, shell slot toggles/events)
    // into SlotBus while a profile is active.
    Connections {
        target: Hyprland
        enabled: manager.active

        function onRawEvent(event: HyprlandEvent): void {
            if (event.name !== "custom")
                return;
            const data = String(event.data ?? "");
            if (data === "muda-snap>>preview>>clear") {
                shellBus.emit("snap.preview", "", { clear: true });
            } else if (data.startsWith("muda-snap>>preview>>")) {
                const parts = data.slice("muda-snap>>preview>>".length).split(",");
                if (parts.length >= 6) {
                    const x = Number(parts[2]);
                    const y = Number(parts[3]);
                    const w = Number(parts[4]);
                    const h = Number(parts[5]);
                    if (isFinite(x) && isFinite(y) && isFinite(w) && isFinite(h)) {
                        shellBus.emit("snap.preview", parts[0], {
                            zone: parts[1],
                            x: x,
                            y: y,
                            w: w,
                            h: h
                        });
                    }
                }
            } else if (data.startsWith("muda-snap>>assist>>")) {
                const [screen, x, y, w, h, ...windows] = data.slice("muda-snap>>assist>>".length).split(",");
                shellBus.emit("snap.assist", windows.length ? screen : "", { x: Number(x), y: Number(y), w: Number(w), h: Number(h), windows: windows });
            } else if (data.startsWith("muda-snap>>layouts>>")) {
                const [screen, x, y, address] = data.slice("muda-snap>>layouts>>".length).split(",");
                shellBus.emit("snap.layouts", address ? screen : "", address ? { x: Number(x), y: Number(y), address: address } : { drop: screen === "drop" });
            } else if (data.startsWith("muda-snap>>rest>>")) {
                const [screen, x, y, address] = data.slice("muda-snap>>rest>>".length).split(",");
                shellBus.emit("snap.rest", address ? screen : "", address ? { x: Number(x), y: Number(y), address: address } : { now: screen === "clear" });
            } else if (data.startsWith("muda-shell>>toggle>>")) {
                const slot = data.slice("muda-shell>>toggle>>".length).trim();
                if (slot !== "" && manager.providesSlot(slot))
                    shellBus.toggle(slot, Hypr.focusedMonitor?.name ?? "");
            } else if (data.startsWith("muda-shell>>event>>")) {
                const topic = data.slice("muda-shell>>event>>".length).trim();
                if (topic !== "") {
                    const payload = (topic === "altTab.next" || topic === "altTab.prev") ? { holdAlt: true } : null;
                    shellBus.emit(topic, "", payload);
                }
            }
        }
    }

    SlotBus {
        id: shellBus

        onSlotOpenChanged: (slot, screenName, isOpen) => {
            shellServices.diagnostics.did(isOpen ? "opened" : "closed", slot);
            if (isOpen && manager.active && slot === "widgets" && shellServices.weather.isStale())
                Qt.callLater(() => shellServices.weather.reload());
        }
    }

    CaptureHost {
        services: shellServices
        bus: shellBus
        hasPanel: manager.active && manager.providesSlot("screenshot")
        hasRecorder: manager.active && manager.providesSlot("recorder")
        tokens: manager.active ? manager.currentSpec?.tokens ?? null : null
    }

    DesktopHost {
        services: shellServices
        bus: shellBus
        plain: !manager.active && manager.switchState === "idle"
    }

    SmallTools {
        services: shellServices
        bus: shellBus
        provides: slot => manager.active && manager.providesSlot(slot)
    }

    Follow {
        services: shellServices
        bus: shellBus
        provides: slot => manager.active && manager.providesSlot(slot)
    }

    LazyLoader {
        id: lockHostLoader

        active: GlobalConfig.lock.enabled && manager.active
        component: LockHost {
            services: shellServices
            bus: shellBus
        }
    }

    // Keep fallback notification popups alive when a profile replaces Drawers (provides bar)
    // without supplying its own notifications slot.
    LazyLoader {
        id: fallbackNotifsLoader

        active: manager.active && manager.activeSlotNames.includes("bar") && !manager.activeSlotNames.includes("notifications")
        component: FallbackNotifPopups {
            services: shellServices
        }
    }

    // Forward Caelestia shortcut and drawers IPC toggles to SlotBus when a profile owns the slot.
    Variants {
        model: manager.active ? Screens.screens : []

        Scope {
            id: stateBridge

            required property ShellScreen modelData
            readonly property var screenState: ShellState.forScreen(modelData)
            readonly property string screenName: modelData.name

            function forwardSlot(stateProp, slotName) {
                if (!screenState || !screenState[stateProp])
                    return;
                if (!manager.providesSlot(slotName))
                    return;
                screenState[stateProp] = false;
                shellBus.toggle(slotName, screenName);
            }

            Connections {
                target: stateBridge.screenState

                function onLauncherChanged(): void {
                    stateBridge.forwardSlot("launcher", "launcher");
                }

                function onSessionChanged(): void {
                    stateBridge.forwardSlot("session", "power");
                }

                function onDashboardChanged(): void {
                    stateBridge.forwardSlot("dashboard", "quickSettings");
                }

                function onSidebarChanged(): void {
                    stateBridge.forwardSlot("sidebar", "notifications");
                }

                function onUtilitiesChanged(): void {
                    stateBridge.forwardSlot("utilities", "quickSettings");
                }
            }
        }
    }

    ModuleManager {
        id: moduleManager
    }

    Curtain {
        id: curtain

        finished: !["staging", "committing"].includes(manager.switchState) && shellServices.setups.dressed && shellServices.wallpaper.awaited.length === 0
        locked: shellServices.session.locked
        motion: shellServices.system.motionScale
    }

    ProfileManager {
        id: manager

        services: shellServices
        bus: shellBus
        engineHosts: ({
            lock: lockHostLoader.item
        })

        onProfileCommitted: (name, fallback) => {
            SysInfo.style = [name, fallback].filter(Boolean);
            Colours.grey = SysInfo.style.includes("nothing");
            root.syncSettingsKit(name, fallback);
            if (manager.switchState === "ready") {
                root.hasDeferredOutside = false;
                root.applyOutside(name, fallback);
            } else {
                root.deferredOutsideName = name;
                root.deferredOutsideFallback = fallback;
                root.hasDeferredOutside = true;
            }
        }

        onRoomChanged: Hypr.roomChanged()
        onProfileUnloaded: {
            root.saveChoice();
            root.readySlotNames = [];
            root.hasDeferredOutside = false;
            SysInfo.style = ["default"];
            Colours.grey = false;
            SettingsKit.reset();
            moduleManager.reapplyAll("default", Colours.mode === ColoursImpl.Light ? "light" : "dark", ({}));
            Hypr.extras.message('eval require("hyprland.profiles").reset()');
            root.enqueueThemeTask({ action: "reset" });
        }
    }

    InternalIpc.Handler {
        target: "profile"

        function switchTo(name: string): string {
            return root.choose(name);
        }

        function list(): string {
            return JSON.stringify(root.list());
        }

        function listSlots(): string {
            return JSON.stringify(manager.listSlots());
        }

        function saveUserProfile(name: string, text: string): string {
            return JSON.stringify(manager.saveUserProfile(name, text));
        }

        function current(): string {
            return manager.currentProfile;
        }

        function status(): string {
            return manager.statusJson();
        }

        // "#rrggbb", "auto" (from the wallpaper) or "" for the one the style ships with
        function setAccent(colour: string): string {
            if (colour === "")
                shellServices.accent.reset();
            else if (colour === "auto")
                shellServices.accent.setAutomatic(true);
            else
                shellServices.accent.pick(colour);
            return shellServices.accent.value;
        }

        // 0-100: how far the greys of surfaces go towards the accent
        function setTint(amount: int): int {
            shellServices.accent.setTint(Math.max(0, Math.min(100, amount)));
            return shellServices.accent.tint;
        }

        // Blur and shape of windows, as in Personalization > Colors: setGlass blur true, setGlass corners square
        function setGlass(key: string, value: string): string {
            if (key === "" || key === "reset") {
                shellServices.accent.resetGlass();
            } else {
                try {
                    shellServices.accent.setGlass(key, JSON.parse(value));
                } catch (e) {
                    shellServices.accent.setGlass(key, value);
                }
            }
            return JSON.stringify(shellServices.accent.glass);
        }

        function setMode(mode: string): string {
            const next = String(mode ?? "").trim();
            if (next !== "dark" && next !== "light")
                return "error: mode must be dark or light";
            shellServices.profile.setMode(next);
            if (manager.active) {
                const fallback = manager.currentSpec ? (manager.currentSpec.parentName || "") : "";
                root.syncSettingsKit(manager.currentProfile, fallback);
            }
            return shellServices.profile.mode;
        }
    }

    InternalIpc.Handler {
        target: "setups"

        function list(): string {
            const setups = shellServices.setups;
            return setups.list.map(s => `${s.id === setups.current ? "*" : " "} ${s.name}  (${setups.stylesOf(s.id).join(", ")})`).join("\n");
        }

        function wear(name: string): string {
            const setups = shellServices.setups, one = setups.list.find(s => s.name.toLowerCase() === name.trim().toLowerCase());
            if (one)
                setups.wear(one.id);
            return one ? one.name : `error: no setup is called ${name}`;
        }

        function next(): string {
            return shellServices.setups.next();
        }

        function create(name: string): string {
            return shellServices.setups.create(name) ? "ok" : "error: one moment, a setup is still being put on";
        }
    }

    InternalIpc.Handler {
        target: "modules"

        function list(): string {
            return JSON.stringify(moduleManager.modules);
        }

        function refresh(): void {
            moduleManager.refresh(manager.currentProfile, shellServices.programMode);
        }

        function setEnabled(name: string, enabled: bool, consentGranted: bool): void {
            moduleManager.setEnabled(name, enabled, consentGranted, manager.currentProfile, shellServices.programMode, manager.currentSpec?.tokens ?? ({}));
        }
    }

    Component.onCompleted: {
        // The variable wins ("none" for no profile), then the last choice
        const forced = String(Quickshell.env("MUDA_PROFILE") || "").trim();
        let initial = forced || String(choiceStore.text()).trim();
        const mode = String(modeStore.text()).trim();
        if (mode === "light" || mode === "dark")
            shellServices.profile.chosen = mode;
        // Safe loading (bin/muda): a style of the user's own waits, the one it is made from does not
        if (Quickshell.env("MUDA_SAFE") === "1") {
            const own = manager.list().find(p => p.name === initial && p.source === "user");
            if (own)
                initial = own.extends || "none";
        }
        if (initial === "" || initial === "none" || !JSON.parse(manager.switchProfile(initial)).ok) {
            moduleManager.startup("", Colours.mode === ColoursImpl.Light ? "light" : "dark", ({}));
            // Reset Hyprland visual profile if a previous run switched live and restarted plain.
            Hypr.extras.message('eval local ok, p = pcall(require, "hyprland.profiles"); if ok and p.current() ~= "default" then p.reset() end');
            // Reset GTK/Qt/icon/cursor theme only if theme-state.json names a non-default active profile.
            if (root.hasActiveNonDefaultTheme())
                root.enqueueThemeTask({ action: "reset" });
            shellColours.restart();
        }
        manager.curtain = curtain;
    }
}
