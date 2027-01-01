pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia.Config
import Caelestia.Scheme
import qs.components
import qs.modules.nexus
import qs.services
import qs.utils

// Bridges the profile system into Caelestia's shell.
// When no profile is active (MUDA_PROFILE unset and switchTo not called), nothing is loaded
// and Caelestia runs identically to before.
Scope {
    id: root

    readonly property bool active: manager.active
    readonly property var activeSlotNames: manager.stableProfile !== "" ? manager.activeSlotNames : []
    readonly property alias wantsUptime: shellServices.wantsUptime

    // For the settings app: list() again whenever listRevision changes
    readonly property int listRevision: styleFiles.listRevision
    readonly property string choiceFile: `${styleFiles.userRoot}/profile`
    readonly property var styles: [manager.currentProfile, manager.currentSpec?.parentName].filter(Boolean)
    property var pendingChoice: null // null: nobody has chosen, a style that fails is not a choice

    function list(): var {
        return styleFiles.list().map(style => Object.assign(style, { current: style.name === manager.currentProfile }));
    }

    // What the user chooses is kept for the next login, once it works
    function choose(name: string): string {
        pendingChoice = manager.isPlain(name) ? "" : name;
        const answer = manager.switchProfile(name);
        if (answer.ok)
            saveChoice();
        else
            pendingChoice = null;
        return JSON.stringify(answer);
    }

    function saveChoice(): void {
        if (pendingChoice === null)
            return;
        const works = manager.currentProfile === pendingChoice && (pendingChoice === "" || manager.switchState === "ready");
        if (works && String(choiceStore.text()).trim() !== pendingChoice)
            choiceStore.setText(`${pendingChoice}\n`);
    }

    SignInLook {
        services: shellServices
        look: manager.active ? (manager.currentSpec?.slots?.lock?.impl ?? "") : "default"
    }

    FileView {
        id: modeStore

        path: `${styleFiles.userRoot}/mode`
        blockLoading: true
        printErrors: false
    }

    FileView {
        id: choiceStore

        path: root.choiceFile
        blockLoading: true
        printErrors: false
    }

    function kitTokens(): var {
        return Object.assign({}, manager.currentSpec?.tokens, { mode: shellServices.profile.mode });
    }

    Kept {
        id: groundFile

        name: "ground"
    }

    function keepGroundForSignIn(): void {
        const { r, g, b } = SettingsKit.kit?.bg ?? Colours.palette.surface;
        const colour = String(Qt.rgba(r, g, b, 1));
        if (groundFile.stored.colour !== colour)
            groundFile.put({ colour });
    }

    function dressSettings(): void {
        const roots = [styleFiles.userRoot, styleFiles.shippedRoot];
        const folders = [].concat(...root.styles.map(style => roots.map(top => ({ style, path: `${top}/styles/${style}/settings` }))));
        const kit = folders.find(f => styleFiles.read(`${f.path}/Kit.qml`).ok);
        if (kit)
            SettingsKit.apply(kit.style, `file://${kit.path}`, root.kitTokens());
        else
            SettingsKit.reset();
    }

    ProfileFiles {
        id: styleFiles

        services: shellServices
        hostedSlots: Object.keys(manager.engineHosts)
    }

    ProgramTheme {
        id: programs

        files: styleFiles
        onDressed: {
            if (!outside.running)
                shellServices.access.programsDressed();
        }
    }

    Services {
        id: shellServices

        active: manager.active
        hasPolkitSlot: manager.providesSlot("polkit")
        lockHost: lockHostLoader.item
        modules: moduleManager
        tokens: manager.currentSpec?.tokens ?? ({})
        chooseStyle: name => root.choose(name)
        listStyles: () => root.list()
    }

    Binding {
        target: shellServices.accent
        property: "shipped"
        value: manager.currentSpec?.shippedAccent ?? ""
    }

    Binding {
        target: Colours
        property: "grey"
        value: manager.currentSpec?.tokens?.greyShell === true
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
            root.applyOutside();
        }
    }

    function luaGlass(glass: var): string {
        const plain = v => typeof v === "string" ? Hypr.luaString(v) : String(v);
        return ["blur", "clear", "softness", "fade", "corners", "border", "shadow"].map(k => `, ${k} = ${plain(glass[k])}`).join("");
    }

    // Modules, window frames and app themes: what is outside the shell
    function applyOutside(): void {
        const name = manager.currentProfile;
        const fallback = manager.currentSpec.parentName;
        const mode = shellServices.profile.mode;
        const accent = shellServices.accent;
        root.keepGroundForSignIn();
        moduleManager.reapplyAll();
        const look = `{ mode = ${Hypr.luaString(mode)}, accent = ${Hypr.luaString(accent.value)}, accent_frame = ${accent.onFrames}, tint = ${accent.tint}, ramp = ${Hypr.luaString(accent.ramp)}${root.luaGlass(accent.glass)} }`;
        Hypr.extras.message(`eval require("hyprland.profiles").apply(${Hypr.luaString(name)}, ${fallback ? Hypr.luaString(fallback) : "nil"}, ${look})`);
        const option = (key, value, wanted) => wanted ? [key, value] : [];
        programs.wear([name, "--mode", mode,
            ...option("--fallback", fallback, fallback),
            ...root.contrastOption(),
            ...option("--accent", accent.value, accent.changed && accent.value),
            ...option("--pointer", [name, ...root.stylePointers()].join(","), root.stylePointers().length > 0),
            ...option("--tint", String(accent.tint), accent.programs && accent.tint > 0),
            ...option("--hue", accent.value, accent.programs && accent.tint > 0)]);
    }

    function contrastOption(): list<string> {
        return shellServices.access.highContrast.on ? ["--contrast"] : [];
    }

    function stylePointers(): list<string> {
        return [].concat(manager.currentSpec?.tokens?.pointer ?? []).map(String);
    }

    function wearPointer(): void {
        shellServices.access.wear(manager.currentProfile || "default", manager.currentSpec?.parentName ?? "", root.stylePointers());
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
            manager.refreshTokens();
            outside.restart();
        }

        function onPreviewed(): void {
            manager.refreshTokens();
        }
    }

    Connections {
        target: shellServices.access.highContrast

        function onOnChanged(): void {
            if (manager.active) {
                manager.refreshTokens();
                outside.restart();
            } else if (shellServices.access.highContrast.on)
                outside.restart();
            else
                programs.giveBack(root.contrastOption());
        }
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

        interval: manager.active ? 400 : 1000
        onTriggered: {
            if (manager.active) {
                root.applyOutside();
                return;
            }
            root.keepGroundForSignIn();
            if (!programs.waiting)
                programs.wear(["default", ...root.contrastOption()]);
        }
    }

    Connections {
        target: shellServices

        function onProgramModeChanged(): void {
            if (!manager.active)
                moduleManager.reapplyAll();
        }
    }

    Connections {
        target: manager.active ? null : Colours.palette

        function onChanged(): void {
            outside.restart();
        }
    }

    HyprEvents {
        enabled: manager.active
        bus: shellBus
        provides: slot => manager.providesSlot(slot)
    }

    SlotBus {
        id: shellBus

        onSlotOpenChanged: (slot, screenName, isOpen) => {
            shellServices.diagnostics.did(isOpen ? "opened" : "closed", slot);
            if (slot === "notifications")
                Notifs.forgetMissed();
            if (isOpen && manager.active && slot === "widgets")
                Qt.callLater(() => shellServices.weather.reload());
        }
    }

    CaptureHost {
        services: shellServices
        bus: shellBus
        hasPanel: manager.providesSlot("screenshot")
        hasRecorder: manager.providesSlot("recorder")
        tokens: manager.currentSpec?.tokens ?? null
    }

    DesktopHost {
        services: shellServices
        bus: shellBus
        plain: !manager.active && manager.switchState === "idle"
    }

    ScreenKeyboard {
        services: shellServices
    }

    SmallTools {
        services: shellServices
        bus: shellBus
        provides: slot => manager.providesSlot(slot)
    }

    Follow {
        services: shellServices
        bus: shellBus
        provides: slot => manager.providesSlot(slot)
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
    OpenedPart {
        asked: manager.providesSlot("bar") && !manager.providesSlot("notifications")
        file: Qt.resolvedUrl("FallbackNotifPopups.qml")
        given: ({ services: shellServices })
    }

    // Forward Caelestia shortcut and drawers IPC toggles to SlotBus when a profile owns the slot.
    Variants {
        model: manager.active ? Screens.screens : []

        Scope {
            id: stateBridge

            required property ShellScreen modelData
            readonly property var screenState: modelData ? ShellState.forScreen(modelData) : null
            readonly property string screenName: modelData?.name ?? ""

            function forward(asked: string, slot: string): void {
                if (!stateBridge.screenName || !stateBridge.screenState?.[asked] || !manager.providesSlot(slot))
                    return;
                stateBridge.screenState[asked] = false;
                shellBus.toggle(slot, stateBridge.screenName);
            }

            Connections {
                target: stateBridge.screenState

                function onLauncherChanged(): void {
                    stateBridge.forward("launcher", "launcher");
                }

                function onSessionChanged(): void {
                    stateBridge.forward("session", "power");
                }

                function onDashboardChanged(): void {
                    stateBridge.forward("dashboard", "quickSettings");
                }

                function onSidebarChanged(): void {
                    stateBridge.forward("sidebar", "notifications");
                }

                function onUtilitiesChanged(): void {
                    stateBridge.forward("utilities", "quickSettings");
                }
            }
        }
    }

    ModuleManager {
        id: moduleManager

        worn: () => ({
                styles: manager.active ? root.styles : ["default"],
                mode: manager.active ? shellServices.profile.mode : shellServices.programMode,
                tokens: manager.currentSpec?.tokens ?? ({})
            })
    }

    Curtain {
        id: curtain

        finished: !["staging", "committing"].includes(manager.switchState) && shellServices.setups.dressed && shellServices.wallpaper.awaited.length === 0
        locked: shellServices.session.locked
        motion: shellServices.system.motionScale
    }

    ProfileManager {
        id: manager

        files: styleFiles
        services: shellServices
        bus: shellBus
        engineHosts: ({
            lock: lockHostLoader.item
        })

        onSwitchStateChanged: {
            if (manager.switchState === "ready") {
                root.applyOutside();
                root.saveChoice();
            }
            if (["ready", "idle"].includes(manager.switchState))
                root.wearPointer();
        }
        onTokensRefreshed: SettingsKit.updateTokens(root.kitTokens())
        onProfileCommitted: {
            SysInfo.style = root.styles;
            root.dressSettings();
        }

        onRoomChanged: Hypr.roomChanged()
        onProfileUnloaded: {
            root.saveChoice();
            SysInfo.style = ["default"];
            SettingsKit.reset();
            root.keepGroundForSignIn();
            moduleManager.reapplyAll();
            Hypr.extras.message('eval require("hyprland.profiles").reset()');
            programs.giveBack(root.contrastOption());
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
            return JSON.stringify(styleFiles.listSlots());
        }

        function saveUserProfile(name: string, text: string): string {
            return JSON.stringify(styleFiles.save(name, text));
        }

        function current(): string {
            return manager.currentProfile;
        }

        function status(): string {
            return JSON.stringify(manager.status());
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
            moduleManager.refresh();
        }

        function setEnabled(name: string, enabled: bool, consentGranted: bool): void {
            moduleManager.setEnabled(name, enabled, consentGranted);
        }
    }

    Component.onCompleted: {
        shellServices.accent.store.waitForJob();
        // The variable wins ("none" for no profile), then the last choice
        const forced = String(Quickshell.env("MUDA_PROFILE") || "").trim();
        let initial = forced || String(choiceStore.text()).trim();
        const mode = String(modeStore.text()).trim();
        if (mode === "light" || mode === "dark")
            shellServices.profile.chosen = mode;
        // Safe loading (bin/muda): a style of the user's own waits, the one it is made from does not
        if (Quickshell.env("MUDA_SAFE") === "1") {
            const own = styleFiles.list().find(p => p.name === initial && p.source === "user");
            if (own)
                initial = own.extends || "none";
        }
        if (initial === "" || initial === "none" || !manager.switchProfile(initial).ok) {
            moduleManager.startPlain();
            // Reset Hyprland visual profile if a previous run switched live and restarted plain.
            Hypr.extras.message('eval local ok, p = pcall(require, "hyprland.profiles"); if ok and p.current() ~= "default" then p.reset() end');
            // Reset GTK/Qt/icon/cursor theme only if theme-state.json names a non-default active profile.
            if (programs.wearsStyle())
                programs.giveBack(root.contrastOption());
            outside.restart();
            root.wearPointer();
        }
        manager.curtain = curtain;
    }
}
