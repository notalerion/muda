import QtQuick
import Quickshell
import "services"

// Single services facade passed to all slot parts, split one file per service under services/.
// In the prototype, hardware/WM domains are safe stubs; shell/ binds them to live services.
Scope {
    id: root

    // The last moment all of this is there: what outlives it lets go now (styles/windows/Looks.qml)
    signal ending()

    Component.onDestruction: root.ending()

    readonly property alias profile: profileService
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
    readonly property alias switcher: switcherService
    readonly property alias overview: overviewService
    readonly property alias emoji: emojiService
    readonly property alias layouts: layoutsService
    readonly property alias shortcuts: shortcutsService
    readonly property alias menuGrab: menuGrabService
    readonly property alias magnifier: magnifierService
    readonly property alias access: accessService
    readonly property alias timelang: timelangService
    readonly property alias fonts: fontsService
    readonly property alias privacy: privacyService
    readonly property alias security: securityService
    readonly property alias near: nearService
    readonly property alias devices: devicesService
    readonly property alias printers: printersService
    readonly property alias inputs: inputsService
    readonly property alias storage: storageService
    readonly property alias sound: soundService
    readonly property alias sounds: soundsService
    readonly property alias equaliser: equaliserService
    readonly property alias disks: disksService
    readonly property alias care: careService
    readonly property alias diagnostics: diagnosticsService
    readonly property alias gamepads: gamepadsService
    readonly property alias known: knownService
    readonly property alias accounts: accountsService
    readonly property alias deviceKeys: deviceKeysService
    readonly property alias hardware: hardwareService
    readonly property alias updates: updatesService
    readonly property alias widgets: widgetsService
    readonly property alias search: searchService
    readonly property alias pages: pagesService

    ProfileService { id: profileService }
    ClockService { id: clockService }
    WmService { id: wmService }
    AppsService { id: appsService; sessionHost: sessionService }
    SessionService { id: sessionService }
    AudioService { id: audioService }
    BrightnessService { id: brightnessService }
    NetworkService { id: networkService }
    BluetoothService { id: bluetoothService }
    PowerService { id: powerService }
    BatteryService { id: batteryService; hasBattery: powerService.hasBattery; pluggedIn: powerService.charging; percent: powerService.batteryPercent }
    NotificationsService { id: notificationsService }
    MediaService { id: mediaService }
    SystemService { id: systemService }
    TrayService { id: trayService }
    DisplaysService { id: displaysService }
    TaskbarService { id: taskbarService; displays: displaysService; wm: wmService; apps: appsService }
    PolkitService { id: polkitService }
    WallpaperService { id: wallpaperService; activeProfile: profileService.name; widgets: widgetsService }
    I18nService { id: i18nService }
    CaptureService { id: captureService }
    WeatherService { id: weatherService }
    FilesService { id: filesService }
    ClipboardService { id: clipboardService }
    RunService { id: runService }
    HotspotService { id: hotspotService }
    MultitaskingService { id: multitaskingService }
    SwitcherService { id: switcherService; wm: wmService; multitasking: multitaskingService }
    OverviewService { id: overviewService; wm: wmService; multitasking: multitaskingService }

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
    DevicesService { id: devicesService }
    PrintersService { id: printersService }
    DeviceKeysService { id: deviceKeysService; inputs: inputsService; network: networkService; layouts: layoutsService; apps: appsService; shortcuts: shortcutsService }
    InputsService { id: inputsService }
    HardwareService { id: hardwareService; style: profileService.name }
    UpdatesService { id: updatesService }
    WidgetsService { id: widgetsService; services: root }
    SearchService { id: searchService }
    PagesService { id: pagesService }
    StorageService { id: storageService }
    DisksService { id: disksService }
    CareService { id: careService; storage: storageService }
    DiagnosticsService { id: diagnosticsService; style: profileService.name }
    SoundService { id: soundService; audio: audioService }
    SoundsService { id: soundsService }
    EqualiserService { id: equaliserService }
    GamepadsService { id: gamepadsService }
    KnownService { id: knownService; displays: displaysService; system: systemService; taskbar: taskbarService; wallpaper: wallpaperService; inputs: inputsService }

    AccountsService { id: accountsService }

    MenuGrabService {
        id: menuGrabService
    }

    MagnifierService {
        id: magnifierService
    }

    AccessService {
        id: accessService
    }

    TimeLanguageService { id: timelangService }
    FontsService { id: fontsService }
    PrivacyService { id: privacyService }
    SecurityService { id: securityService; privacy: privacyService }
    NearService { id: nearService; security: securityService }
}
