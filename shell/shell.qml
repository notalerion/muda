//@ pragma UseQApplication
//@ pragma Env QS_CRASHREPORT_URL=https://github.com/notalerion/muda/issues/new
//@ pragma DefaultEnv QS_NO_RELOAD_POPUP=1
//@ pragma DefaultEnv QS_DROP_EXPENSIVE_FONTS=1
//@ pragma DefaultEnv QSG_RENDER_LOOP=threaded
//@ pragma DefaultEnv QT_QUICK_FLICKABLE_WHEEL_DECELERATION=10000

import QtQuick
import Quickshell
import Caelestia.Config
import Caelestia.Services
import qs.services
import qs.utils
import qs.modules.background
import qs.modules.drawers
import qs.modules.extras
import qs.modules.firststart
import qs.modules.lock
import qs.modules.near
import qs.modules.updating
import qs.modules.signin
import qs.profiles
import qs.daemons

ShellRoot {
    id: root

    settings.watchFiles: Quickshell.env("CAELESTIA_DEV") === "1" || Quickshell.env("MUDA_DEV") === "1"

    Component.onCompleted: {
        // Force certain singletons to load on shell init instead of lazily
        Notifs;
        Players;
        Brightness;
        LibConfig;

        if (GlobalConfig.utilities.vpn.enabled)
            VPN;
    }

    FontLoader {
        source: Quickshell.shellPath("assets/google-sans-flex/GoogleSansFlex-VariableFont_GRAD,ROND,opsz,slnt,wdth,wght.ttf")
    }

    Binding {
        target: ShellState
        property: "shellRoot"
        value: root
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

    // Profile system (inactive when MUDA_PROFILE is unset; shell behaves unchanged without a profile)
    ProfileHost {
        id: profileHost
    }

    // Modules
    // Keep the wallpaper layer behind desktop slots; hide Caelestia's clock/visualiser when a desktop slot owns the surface.
    LazyLoader {
        active: true
        component: Background {
            wallpaperOnly: profileHost.activeSlotNames.includes("desktop")
        }
    }

    LazyLoader {
        active: !profileHost.activeSlotNames.includes("bar")
        component: Drawers {}
    }

    Loader {
        active: Config.lock.enabled
        sourceComponent: LockControl {}
    }

    Loader {
        active: Config.lock.enabled && !profileHost.active
        sourceComponent: Lock {}
    }

    SignInHost {}
    FirstStartHost {}
    Extras {}
    NearHost {}
    UpdateHost {}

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
}
