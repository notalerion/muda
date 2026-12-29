import QtQuick
import Quickshell
import "services"

// Single services facade passed to all slot parts, split one file per service under services/.
// In the prototype, hardware/WM domains are safe stubs; shell/ binds them to live services.
Scope {
    id: root

    readonly property alias profile: profileService
    readonly property alias clock: clockService
    readonly property alias wm: wmService
    readonly property alias apps: appsService
    readonly property alias session: sessionService
    readonly property alias audio: audioService
    readonly property alias brightness: brightnessService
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
    TaskbarService { id: taskbarService }
    PolkitService { id: polkitService }
    WallpaperService { id: wallpaperService; activeProfile: profileService.name }
    I18nService { id: i18nService }
    CaptureService { id: captureService }
    WeatherService { id: weatherService }
    FilesService { id: filesService }
    ClipboardService { id: clipboardService }
    RunService { id: runService }
    HotspotService { id: hotspotService }
    MultitaskingService { id: multitaskingService }
}
