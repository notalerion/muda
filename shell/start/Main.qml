import QtQuick
import Quickshell
import Caelestia.Config
import Caelestia.Services
import qs.components.filedialog
import qs.services
import qs.utils
import qs.modules.background
import qs.modules.drives
import qs.modules.extras
import qs.modules.feedback
import qs.modules.firststart
import qs.modules.lock
import qs.modules.near
import qs.modules.reserve
import qs.modules.updating
import qs.modules.signin
import qs.modules.whatsnew
import qs.profiles
import qs.daemons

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
        source: Quickshell.shellPath("assets/google-sans-flex/GoogleSansFlex-VariableFont_GRAD,ROND,opsz,slnt,wdth,wght.ttf")
    }

    Binding {
        target: ShellState
        property: "shellRoot"
        value: root.shellRoot
    }

    Binding {
        target: SysInfo
        property: "uptimeVisible"
        value: SessionManager.locked || profileHost.wantsUptime || Screens.screens.some(s => {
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

    SignInHost {}
    FilePickHost {}
    FirstStartHost {}
    Extras {}
    NearHost {}
    FeedbackHost {}
    UpdateHost {}
    WhatsNewHost {}
    DriveHost {}
    ReserveHost {}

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
