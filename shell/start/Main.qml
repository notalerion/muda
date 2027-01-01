import QtQuick
import Quickshell
import Caelestia.Config
import Caelestia.Services
import qs.components.filedialog
import qs.services
import qs.utils
import qs.modules.background
import qs.modules.extras
import qs.modules.feedback
import qs.modules.lock
import qs.modules.reserve
import qs.modules.nexus
import qs.profiles
import qs.daemons
// Only windows opened by address are in these. Without the import their files do not know each other
import qs.modules.firststart
import qs.modules.near
import qs.modules.signin
import qs.modules.updating

// Everything the shell consists of. shell.qml starts it
Scope {
    id: root

    required property ShellRoot shellRoot

    // At the start a style is still on its way: Caelestia's own bar and panels wait until it stands or has failed,
    // instead of being built first and thrown away
    property bool settled: false

    Component.onCompleted: {
        // Force certain singletons to load on shell init instead of lazily
        Notifs;
        Players;
        Brightness;
        LibConfig;

        if (GlobalConfig.utilities.vpn.enabled)
            VPN;

        Qt.callLater(() => {
            if (!profileHost.active)
                root.settled = true;
        });
    }

    FontLoader {
        source: Quickshell.shellPath("assets/google-sans-flex/GoogleSansFlex-VariableFont_ROND,opsz,wdth,wght.ttf")
    }

    Binding {
        target: ShellState
        property: "shellRoot"
        value: root.shellRoot
    }

    Binding {
        target: SysInfo
        property: "uptimeVisible"
        value: (SessionManager.locked && Power.screensOn) || profileHost.wantsUptime || Screens.screens.some(s => {
            const cfg = GlobalConfig.forScreen(s.name);
            if (!cfg.dashboard.enabled || !cfg.dashboard.showDashboard)
                return false;
            return (ShellState.forScreen(s)?.dashboard ?? false) || (ShellState.componentsFor(s)?.panels?.dashboard?.visible ?? false);
        })
    }

    Loader {
        source: "Fingers.qml"
    }

    // Profile system (inactive when MUDA_PROFILE is unset; shell behaves unchanged without a profile)
    ProfileHost {
        id: profileHost

        onActiveChanged: {
            if (!active)
                root.settled = true;
        }
        onActiveSlotNamesChanged: {
            if (activeSlotNames.length > 0)
                root.settled = true;
        }
    }

    // Modules
    // Keep the wallpaper layer behind desktop slots; hide Caelestia's clock/visualiser when a desktop slot owns the surface.
    LazyLoader {
        active: true
        component: Background {
            wallpaperOnly: !root.settled || profileHost.activeSlotNames.includes("desktop")
        }
    }

    // By address, and no LazyLoader, which reads it also while off: some 150 files that a style with its own bar does not need
    Loader {
        active: root.settled && !profileHost.activeSlotNames.includes("bar")
        source: "../modules/drawers/Drawers.qml"
    }

    Loader {
        active: Config.lock.enabled
        sourceComponent: LockControl {}
    }

    Loader {
        active: Config.lock.enabled && !profileHost.active
        source: "../modules/lock/Lock.qml"
    }

    FilePickHost {}
    Extras {}
    FeedbackHost {}
    ReserveHost {}

    readonly property var services: SettingsKit.services

    component OpenedWindow: Loader {
        required property var asked

        active: Boolean(asked)
    }

    OpenedWindow {
        asked: NetworkSignIn.open
        source: "../modules/signin/SignInWindow.qml"
    }
    OpenedWindow {
        asked: root.services?.firstStart.open
        source: "../modules/firststart/FirstStartWindow.qml"
    }
    OpenedWindow {
        asked: root.services?.openAgain.asking
        source: "../modules/extras/OpenAgain.qml"
    }
    OpenedWindow {
        asked: root.services?.games.open
        source: "../modules/extras/Games.qml"
    }
    OpenedWindow {
        asked: root.services?.near.window
        source: "../modules/near/NearWindow.qml"
    }
    OpenedWindow {
        asked: root.services?.diagnostics.asking
        source: "../modules/feedback/FeedbackWindow.qml"
    }
    OpenedWindow {
        asked: root.services?.diagnostics.telling && root.services.diagnostics.aloneKnown
        source: "../modules/feedback/ReportsCard.qml"
    }
    OpenedWindow {
        asked: root.services?.updates.showing
        source: "../modules/updating/UpdateWindow.qml"
    }
    OpenedWindow {
        asked: root.services?.whatsNew.open
        source: "../modules/whatsnew/WhatsNew.qml"
    }
    OpenedWindow {
        asked: root.services?.devices.asked
        source: "../modules/drives/DrivePassword.qml"
    }

    // Daemons
    Shortcuts {}
    IpcReceiver {}
    BatteryMonitor {}
    BlurController {}
    Animations {}
    GameMode {}
    IdleInhibit {}
    IdleMonitors {}
    PowerControl {}
    SaverMode {}
    ReserveMode {}
}
