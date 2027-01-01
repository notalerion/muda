import QtQuick
import Quickshell
import Caelestia
import Caelestia.Config
import Caelestia.Scheme
import Caelestia.State
import qs.components.misc
import qs.services
import qs.modules.nexus

Scope {
    id: root

    // Over a game or a film no panel opens; a window of our own (Settings as large as the screen) is neither
    readonly property bool hasFullscreen: Hypr.hasFullscreenWindow(Hypr.focusedMonitor) && !root.ownFullscreen
    readonly property bool ownFullscreen: Hypr.toplevels.values.some(t => {
        const w = Hypr.ipc(t);
        return w?.fullscreen > 1 && w.class === "org.quickshell" && t.workspace === Hypr.focusedMonitor?.activeWorkspace;
    })

    readonly property bool startOverFullscreen: SettingsKit.active && Boolean(SettingsKit.tokens?.startOverFullscreen)

    readonly property var pressed: ({
            nexus: () => WindowFactory.open(),
            session: () => root.toggle("session"),
            sidebar: () => root.toggle("sidebar"),
            showall: () => root.toggleAll(["launcher", "dashboard", "osd", "utilities"]),
            clearNotifs: () => Notifs.clear(),
            brightnessUp: () => Brightness.increaseBrightness(),
            brightnessDown: () => Brightness.decreaseBrightness(),
            mediaToggle: () => Players.tell("togglePlaying"),
            mediaPrev: () => Players.tell("previous"),
            mediaNext: () => Players.tell("next"),
            mediaStop: () => Players.active?.stop()
        })

    function opens(drawer: string): bool {
        return !root.hasFullscreen || drawer === "launcher" && root.startOverFullscreen;
    }

    function toggleAll(drawers: var): void {
        const screenState = drawers.every(root.opens) ? ShellState.forActive() : null;
        if (!screenState)
            return;
        const open = !drawers.some(drawer => screenState[drawer]);
        for (const drawer of drawers)
            screenState[drawer] = open;
    }

    function toggle(drawer: string): void {
        const screen = ShellState.forActive()?.modelData.name;
        if (drawer !== "sidebar" || screen && Config.forScreen(screen).sidebar.enabled)
            root.toggleAll([drawer]);
    }

    Variants {
        model: Object.keys(root.pressed)

        // qmllint disable unresolved-type
        CustomShortcut {
            // qmllint enable unresolved-type
            required property string modelData

            name: modelData
            onPressed: root.pressed[modelData]()
        }
    }

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "launcher"
        onReleased: {
            if (ShellState.forActive()?.launcher || !SettingsKit.services?.games?.superIsStill)
                root.toggle("launcher");
        }
    }

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "launcherMeant"
        onReleased: root.toggle("launcher")
    }

    InternalIpc.Handler {
        function toggle(drawer: string): void {
            if (list().split("\n").includes(drawer)) {
                if (["launcher", "session", "dashboard"].includes(drawer) && !root.opens(drawer))
                    return;
                const screenState = ShellState.forActive();
                if (!screenState)
                    return;
                screenState[drawer] = !screenState[drawer];
            } else {
                console.warn(lc, `Drawer "${drawer}" does not exist`);
            }
        }

        function list(): string {
            const screenState = ShellState.forActive();
            if (!screenState)
                return "";
            return Object.keys(screenState).filter(k => typeof screenState[k] === "boolean").join("\n");
        }

        function isOpen(drawer: string): string {
            const screenState = ShellState.forActive();
            if (!screenState || typeof screenState[drawer] !== "boolean")
                return "unknown";
            return screenState[drawer] ? "1" : "0";
        }

        target: "drawers"
    }

    InternalIpc.Handler {
        function open(): void {
            WindowFactory.open();
        }

        // One more window
        function another(): void {
            WindowFactory.create();
        }

        target: "nexus"
    }

    InternalIpc.Handler {
        function info(title: string, message: string, icon: string): void {
            Toaster.toast(title, message, icon, Toast.Info);
        }

        function success(title: string, message: string, icon: string): void {
            Toaster.toast(title, message, icon, Toast.Success);
        }

        function warn(title: string, message: string, icon: string): void {
            Toaster.toast(title, message, icon, Toast.Warning);
        }

        function error(title: string, message: string, icon: string): void {
            Toaster.toast(title, message, icon, Toast.Error);
        }

        target: "toaster"
    }

    InternalIpc.Handler {
        function random(): void {
            Wallpapers.setRandom();
        }

        function pause(): void {
            PersistentState.wallpaperPlaying = false;
        }

        function play(): void {
            PersistentState.wallpaperPlaying = true;
        }

        function togglePlaying(): void {
            PersistentState.wallpaperPlaying = !PersistentState.wallpaperPlaying;
        }

        function isPlaying(): bool {
            return PersistentState.wallpaperPlaying;
        }

        function set(path: string): void {
            Wallpapers.setWallpaper(path);
        }

        function get(): string {
            return Wallpapers.current;
        }

        // Another one for this screen alone
        function setOn(screen: string, path: string): void {
            Wallpapers.setWallpaperForScreen(screen, path);
        }

        function folder(): string {
            return LibConfig.wallpapersDir;
        }

        function wearEverywhere(path: string): string {
            const wallpaper = SettingsKit.services?.wallpaper;
            wallpaper?.wearEverywhere(path);
            return wallpaper ? path : "";
        }

        target: "wallpaper"
    }

    InternalIpc.Handler {
        function set(name: string, flavour: string): void {
            Colours.setScheme(name, flavour);
        }

        function setMode(mode: string): void {
            Colours.setMode(mode === "light" ? ColoursImpl.Light : ColoursImpl.Dark);
        }

        function get(): string {
            return `${Colours.scheme} ${Colours.flavour} ${Colours.mode === ColoursImpl.Light ? "light" : "dark"}`;
        }

        target: "scheme"
    }

    LoggingCategory {
        id: lc

        name: "caelestia.qml.shortcuts"
        defaultLogLevel: LoggingCategory.Info
    }
}
