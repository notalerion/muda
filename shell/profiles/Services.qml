pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia.I18n
import Caelestia.Models
import Caelestia.Services
import qs.services as Live
import qs.components.filedialog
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
    readonly property alias emoji: emojiService
    readonly property alias layouts: layoutsService
    readonly property alias shortcuts: shortcutsService
    readonly property alias magnifier: magnifierService
    readonly property alias access: accessService
    readonly property alias timelang: timelangService
    readonly property alias fonts: fontsService
    readonly property alias privacy: privacyService
    readonly property alias devices: devicesService
    readonly property alias printers: printersService
    readonly property alias inputs: inputsService
    readonly property alias storage: storageService
    readonly property alias sound: soundService
    readonly property alias disks: disksService
    readonly property alias gamepads: gamepadsService
    readonly property alias known: knownService
    readonly property alias accounts: accountsService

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
                root.oldTaskbar = parsed.taskbar;
                root.takeOverTaskbar();
                displaysService.formerMain = String(parsed.taskbar?.mainScreen ?? "");
            } catch (e) {}
        }
    }

    function savePins() {
        pinsFile.setText(JSON.stringify({
            pinnedBar: appsService.pinnedBar,
            pinnedTray: trayService.pinnedIds,
            taskbar: root.oldTaskbar // the options until 2026, as they were: the backup of taskbar.json
        }));
    }

    property var oldTaskbar
    property bool noTaskbarFile: false

    // First start with taskbar.json: the options come from the old place
    function takeOverTaskbar(): void {
        if (!root.noTaskbarFile || !root.oldTaskbar)
            return;
        root.noTaskbarFile = false;
        taskbarService.restore(root.oldTaskbar);
        root.saveTaskbar();
    }

    function saveTaskbar(): void {
        taskbarFile.setText(JSON.stringify(Object.assign({ version: 1 }, taskbarService.stored), null, 2));
    }

    FileView {
        id: taskbarFile

        path: `${Paths.state}/taskbar.json`
        atomicWrites: true
        printErrors: false
        onLoaded: {
            try {
                taskbarService.restore(JSON.parse(text() || "{}"));
            } catch (e) {}
        }
        onLoadFailed: error => {
            if (error !== FileViewError.FileNotFound)
                return;
            root.noTaskbarFile = true;
            root.takeOverTaskbar();
        }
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
        barBlur: taskbarService.blur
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

        mainDisplay: displaysService.main
        active: root.active
    }

    TrayService {
        id: trayService

        active: root.active
        onPinsChanged: root.savePins()
    }

    TaskbarService {
        id: taskbarService

        displays: displaysService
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

        styled: root.active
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

    EmojiService {
        id: emojiService

        locale: i18nService.locale
    }

    LayoutsService {
        id: layoutsService
    }

    ShortcutsService {
        id: shortcutsService
    }

    DevicesService {
        id: devicesService

        locked: SessionManager.locked
        tr: Tr.tr
        launcher: command => AppRun.start(command, Quickshell.env("HOME"))
    }

    PrintersService {
        id: printersService
    }

    InputsService {
        id: inputsService
    }

    StorageService {
        id: storageService
    }

    DisksService {
        id: disksService
    }

    SoundService {
        id: soundService

        audio: audioService
    }

    GamepadsService {
        id: gamepadsService
    }

    OpenersService {
        tr: Tr.tr
        onChoose: sessionService.openSettings("default-apps")
    }

    AccountsService {
        id: accountsService

        chooser: () => facePicker.open()
        onPictureChanged: Live.UserPicture.refresh()
    }

    FileDialog {
        id: facePicker

        title: Tr.tr("Choose a picture")
        filters: FileSystemModel.Images
        onAccepted: path => accountsService.chosen(path)
    }

    MagnifierService {
        id: magnifierService
    }

    AccessService {
        id: accessService
    }

    TimeLanguageService {
        id: timelangService

        tr: Tr.tr
        place: networkService.internet === "full" ? networkService.ssid || "cable" : ""
    }

    FontsService {
        id: fontsService

        tr: Tr.tr
        // The file dialog of the sign-in window
        picker: (title, filters, done) => Live.NetworkSignIn.picking = { title, filters, done }
    }

    PrivacyService {
        id: privacyService

        tr: Tr.tr
        pamDir: Quickshell.shellPath("assets/pam.d")
    }

    // Every style, also without a profile: what goes with each screen, place and device
    KnownService {
        id: knownService

        displays: displaysService
        system: systemService
        taskbar: taskbarService
        brightness: brightnessService
        wallpaper: wallpaperService
        power: powerService
        battery: batteryService
        printers: printersService
        inputs: inputsService
        sinks: Live.Audio.sinks
        sink: Live.Audio.sink
        locked: SessionManager.locked
        tr: Tr.tr
        onChooseSink: node => Live.Audio.setAudioSink(node)
    }

    LazyLoader {
        active: knownService.question !== null && !SessionManager.locked

        NewScreen {
            known: knownService
            style: root.active ? profileService.name : ""
        }
    }
}
