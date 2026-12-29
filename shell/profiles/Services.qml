pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia.Services
import qs.services as Live
import qs.utils
import "services"

// Real services facade backed by Caelestia singletons, split one file per service under services/.
// Parts depend only on this object, never on Caelestia/Hyprland/Quickshell.Services directly.
Scope {
    id: root

    property bool active: false
    property bool hasPolkitSlot: false
    property alias polkitDisabled: polkitService.polkitDisabled
    property alias polkitHostUrl: polkitService.polkitHostUrl
    property var lockHost: null
    readonly property bool wantsUptime: systemService.wantsUptime

    readonly property alias profile: profileService
    readonly property alias accent: accentService
    readonly property alias clock: clockService
    readonly property alias wm: wmService
    readonly property alias apps: appsService
    readonly property alias session: sessionService
    readonly property alias audio: audioService
    readonly property alias brightness: brightnessService
    readonly property alias displays: displaysService
    readonly property alias network: networkService
    readonly property alias bluetooth: bluetoothService
    readonly property alias power: powerService
    readonly property alias battery: batteryService
    readonly property alias notifications: notificationsService
    readonly property alias media: mediaService
    readonly property alias system: systemService
    readonly property alias tray: trayService
    readonly property alias taskbar: taskbarService
    readonly property alias polkit: polkitService
    readonly property alias wallpaper: wallpaperService
    readonly property alias i18n: i18nService
    readonly property alias capture: captureService
    readonly property alias weather: weatherService
    readonly property alias files: filesService
    readonly property alias clipboard: clipboardService
    readonly property alias run: runService
    readonly property alias hotspot: hotspotService
    readonly property alias multitasking: multitaskingService

    // Persistent storage for bar/tray pins and the taskbar options. Without a profile too: the clipboard button is one of them.
    FileView {
        id: pinsFile

        path: `${Paths.state}/profile-pins.json`
        atomicWrites: true
        printErrors: false
        onLoaded: {
            try {
                const parsed = JSON.parse(text() || "{}");
                if (Array.isArray(parsed.pinnedBar))
                    appsService.pinnedBar = parsed.pinnedBar.map(String);
                if (Array.isArray(parsed.pinnedTray))
                    trayService.pinnedIds = parsed.pinnedTray.map(String);
                taskbarService.restore(parsed.taskbar);
            } catch (e) {}
        }
    }

    function savePins() {
        pinsFile.setText(JSON.stringify({
            pinnedBar: appsService.pinnedBar,
            pinnedTray: trayService.pinnedIds,
            taskbar: taskbarService.stored
        }));
    }

    ProfileService {
        id: profileService
    }

    AccentService {
        id: accentService

        profile: root.active ? profileService.name : ""
    }

    ClockService {
        id: clockService

        active: root.active
    }

    WmService {
        id: wmService

        active: root.active
        appsHost: appsService
    }

    AppsService {
        id: appsService

        active: root.active
        sessionHost: sessionService
        onPinsChanged: root.savePins()
    }

    SessionService {
        id: sessionService

        lockHost: root.lockHost
    }

    AudioService {
        id: audioService

        active: root.active
    }

    BrightnessService {
        id: brightnessService

        active: root.active
    }

    DisplaysService {
        id: displaysService

        free: systemService.displayMode === "extend"
    }

    NetworkService {
        id: networkService

        active: root.active
    }

    BluetoothService {
        id: bluetoothService

        active: root.active
    }

    PowerService {
        id: powerService

        active: root.active
    }

    // For every style, also without a profile
    BatteryService {
        id: batteryService

        hasBattery: Live.Power.hasBattery
        pluggedIn: !Live.Power.onBattery
        percent: Live.Power.percent
    }

    Connections {
        target: SessionManager

        function onResumed(): void {
            batteryService.restore();
        }
    }

    NotificationsService {
        id: notificationsService

        active: root.active
    }

    MediaService {
        id: mediaService

        active: root.active
    }

    SystemService {
        id: systemService

        active: root.active
    }

    TrayService {
        id: trayService

        active: root.active
        onPinsChanged: root.savePins()
    }

    TaskbarService {
        id: taskbarService

        onChanged: root.savePins()
    }

    PolkitService {
        id: polkitService

        hostActive: root.active
        hasPolkitSlot: root.hasPolkitSlot
    }

    WallpaperService {
        id: wallpaperService

        active: root.active
        activeProfile: root.active ? profileService.name : ""
        mode: profileService.mode
    }

    I18nService {
        id: i18nService
    }

    CaptureService {
        id: captureService
    }

    WeatherService {
        id: weatherService

        active: root.active
    }

    FilesService {
        id: filesService
    }

    ClipboardService {
        id: clipboardService
    }

    RunService {
        id: runService

        launcher: command => AppRun.start(command, Quickshell.env("HOME"))
    }

    HotspotService {
        id: hotspotService

        active: root.active
    }

    MultitaskingService {
        id: multitaskingService
    }
}
