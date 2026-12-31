pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia.I18n
import Caelestia.Models
import Caelestia.Scheme
import Caelestia.Services
import qs.services as Live
import qs.components.filedialog
import qs.utils
import qs.modules.nexus.pages.styles
import "services"

// Real services facade backed by Caelestia singletons, split one file per service under services/.
// Parts depend only on this object, never on Caelestia/Hyprland/Quickshell.Services directly.
Scope {
    id: root

    // The last moment all of this is there: what outlives it lets go now (styles/windows/Looks.qml)
    signal ending()

    Component.onDestruction: root.ending()

    property bool active: false
    property bool hasPolkitSlot: false
    property alias polkitDisabled: polkitService.polkitDisabled
    property alias polkitHostUrl: polkitService.polkitHostUrl
    property var lockHost: null
    property var modules: null
    property var tokens: ({})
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
    readonly property alias terminal: terminalService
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
    readonly property alias setups: setupsService
    readonly property alias search: searchService
    readonly property alias pages: pagesService
    readonly property alias firstStart: firstStartService
    readonly property alias whatsNew: whatsNewService
    readonly property alias openAgain: openAgainService
    readonly property alias touch: touchService
    readonly property alias games: gamesService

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

    // Without a style the shell has a light switch of its own
    readonly property string programMode: root.active ? profileService.mode : Colours.mode === ColoursImpl.Light ? "light" : "dark"

    TerminalService {
        id: terminalService

        modules: root.modules
        style: root.active ? profileService.name : "default"
        mode: root.programMode
        tokens: root.tokens
    }

    AccentService {
        id: accentService

        profile: root.active ? profileService.name : ""
        mode: profileService.mode
    }

    ClockService {
        id: clockService

        active: root.active || widgetsService.wanted
    }

    WmService {
        id: wmService

        active: root.active
        listed: taskbarService.get("programs")
        appsHost: appsService
        barBlur: taskbarService.blur
    }

    AppsService {
        id: appsService

        tr: Tr.tr
        mode: profileService.mode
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

        active: root.active || widgetsService.wanted
    }

    BrightnessService {
        id: brightnessService

        active: root.active
    }

    DisplaysService {
        id: displaysService

        slowed: Live.Saver.before?.rate ?? null
        styleHolds: root.tokens?.holdWindows ?? true
    }

    // Every style, also without a profile
    FirstStartService {
        id: firstStartService

        tr: Tr.tr
    }

    WhatsNewService {
        id: whatsNewService

        firstStart: firstStartService
        locked: SessionManager.locked
        occupied: () => notificationsService.dnd || Live.Notifs.hasFullscreen()
        ways: ({
                page: name => sessionService.openSettings(name),
                program: role => sessionService.execApp(role),
                report: () => diagnosticsService.ask()
            })
    }

    OpenAgainService {
        id: openAgainService

        tr: Tr.tr
        system: systemService
        notifications: notificationsService
        style: root.active ? profileService.name : "none"
        switchStyle: name => styles.switchTo(name)
    }

    TouchService {
        id: touchService

        usual: root.tokens?.swipes ?? ({})
    }

    GamesService {
        id: gamesService

        tr: Tr.tr
        system: systemService
        power: powerService
        start: (command, folder) => AppRun.start(command, folder)
    }

    StylesBridge {
        id: styles
    }

    NetworkService {
        id: networkService

        active: root.active || firstStartService.open
    }

    BluetoothService {
        id: bluetoothService

        active: root.active
    }

    PowerService {
        id: powerService

        fans: hardwareService
        tr: Tr.tr

        active: root.active
    }

    // For every style, also without a profile
    BatteryService {
        id: batteryService

        hasBattery: Live.Power.hasBattery
        pluggedIn: !Live.Power.onBattery
        percent: Live.Power.realPercent
    }

    Connections {
        target: SessionManager

        function onResumed(): void {
            batteryService.restore();
            hardwareService.restore();
            widgetsService.resumed();
        }
    }

    NotificationsService {
        id: notificationsService

        active: root.active
        recording: captureService.recording
        sharing: privacyService.using.some(u => u.kind === "screen")
        playing: gamesService.playing && gamesService.during.quiet
    }

    MediaService {
        id: mediaService

        active: root.active || widgetsService.wanted
    }

    SystemService {
        id: systemService

        screens: displaysService
        active: root.active || widgetsService.wanted
    }

    TrayService {
        id: trayService

        active: root.active
        onPinsChanged: root.savePins()
    }

    TaskbarService {
        id: taskbarService

        usual: root.tokens?.taskbar ?? ({})

        displays: displaysService
        wm: wmService
        wallpaper: wallpaperService
        apps: appsService
        onChanged: root.saveTaskbar()
    }

    PolkitService {
        id: polkitService

        hostActive: root.active
        hasPolkitSlot: root.hasPolkitSlot
    }

    WallpaperService {
        id: wallpaperService

        chooser: () => wallpaperPicker.open()
        widgets: widgetsService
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
        onPictured: soundsService.play("picture")
    }

    WeatherService {
        id: weatherService

        active: root.active || widgetsService.wanted
    }

    FilesService {
        id: filesService

        tr: Tr.tr
        style: root.active ? profileService.name : "default"
        usual: root.active ? root.tokens?.desktop ?? ({}) : { showIcons: false }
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

    OverviewService {
        id: overviewService

        wm: wmService
        multitasking: multitaskingService
    }

    SwitcherService {
        id: switcherService

        wm: wmService
        multitasking: multitaskingService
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

    SoundsService {
        id: soundsService

        tr: Tr.tr
        sets: root.tokens?.sounds ?? ["ocean"]
        folder: Quickshell.shellPath("assets/sounds")
        hasOutput: Boolean(Live.Audio.sink)
        quiet: () => Live.Notifs.quiet || Live.Notifs.hasFullscreen() || privacyService.using.some(u => u.kind === "microphone")
    }

    Connections {
        target: Live.Sounds

        function onHappened(event: string): void {
            soundsService.play(event);
        }
    }

    DevicesService {
        id: devicesService

        onChanged: added => soundsService.play(added ? "added" : "removed")

        locked: SessionManager.locked
        tr: Tr.tr
        launcher: command => AppRun.start(command, Quickshell.env("HOME"))
    }

    PrintersService {
        id: printersService
    }

    InputsService {
        id: inputsService

        swipes: touchService.swipes
    }

    DeviceKeysService {
        id: deviceKeysService

        tr: Tr.tr
        inputs: inputsService
        network: networkService
        layouts: layoutsService
        apps: appsService
        shortcuts: shortcutsService
    }

    // Every style, also without a profile: lights and fans
    HardwareService {
        id: hardwareService

        tr: Tr.tr
        launcher: command => AppRun.start(command, Quickshell.env("HOME"))
        style: root.active ? profileService.name : "default"
        accent: accentService.value || Colours.palette.primary.toString()
        locked: SessionManager.locked
        onBattery: Live.Power.onBattery
        lidClosed: Live.Power.lidAlone
        low: Live.Reserve.on
        stylePalette: ({ windows: [accent, Qt.lighter(accent, 1.6).toString(), Qt.darker(accent, 2.2).toString()], nothing: ["#d71921", "#ffffff", "#303030"] })[style] ?? [Colours.palette.primary, Colours.palette.tertiary, Colours.palette.secondary].map(c => c.toString())
        volume: Live.Audio.muted ? 0 : Math.min(1, Live.Audio.volume)
        screenLevel: Live.Brightness.monitors[0]?.brightness ?? -1
    }

    // Every style, also without a profile
    PagesService {
        id: pagesService

        session: sessionService
    }

    SearchService {
        id: searchService
    }

    // Every style, also without a profile
    WidgetsService {
        id: widgetsService

        services: root
        palette: Colours.palette
        locked: SessionManager.locked
        still: Live.Saver.on
        glances: !Live.Reserve.on
    }

    // Every style, also without a profile: what the user arranged, by name
    SetupsService {
        id: setupsService

        services: root
        style: root.active ? profileService.name || "default" : "default"
        layout: String(root.tokens?.desktopWidgets ?? (Wallpapers.newcomer ? root.tokens?.firstWidgets : "") ?? "")
        tr: Tr.tr
        themes: () => styles.profiles
    }

    UpdatesService {
        id: updatesService

        tr: Tr.tr
        locked: SessionManager.locked
        waits: Live.Reserve.on
        opener: () => sessionService.openSettings("updates")
    }

    StorageService {
        id: storageService
    }

    DisksService {
        id: disksService
    }

    CareService {
        id: careService

        tr: Tr.tr
        storage: storageService
    }

    // Every style, also without a profile
    DiagnosticsService {
        id: diagnosticsService

        tr: Tr.tr
        style: root.active ? profileService.name : "default"
        collects: true
        firstStart: firstStartService
        locked: SessionManager.locked
        occupied: () => whatsNewService.open || whatsNewService.unseen || notificationsService.dnd || Live.Notifs.hasFullscreen()
    }

    SoundService {
        id: soundService

        audio: audioService
    }

    // Every style, also without a profile
    EqualiserService {
        id: equaliserService

        tr: Tr.tr
        folder: Paths.state
        sink: Live.Audio.sink?.name ?? ""
        sinks: Live.Audio.sinks.map(n => n.name).join(" ")
        filters: Live.Audio.filters
        picker: (title, filters, done) => Live.NetworkSignIn.picking = { title, filters, done }
    }

    GamepadsService {
        id: gamepadsService

        tr: Tr.tr
    }

    OpenersService {
        tr: Tr.tr
        onChoose: sessionService.openSettings("default-apps")
    }

    AccountsService {
        id: accountsService

        tr: Tr.tr
        chooser: () => facePicker.open()
        onPictureChanged: Live.UserPicture.refresh()
    }

    FileDialog {
        id: wallpaperPicker

        title: Tr.tr("Choose a picture or a video")
        filters: FileSystemModel.Images | FileSystemModel.Videos
        onAccepted: path => wallpaperService.setWallpaper(path, wallpaperService.browsedFor)
    }

    FileDialog {
        id: facePicker

        title: Tr.tr("Choose a picture")
        filters: FileSystemModel.Images
        onAccepted: path => accountsService.chosen(path)
    }

    MenuGrabService {
        id: menuGrabService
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

    SecurityService {
        id: securityService

        tr: Tr.tr
        privacy: privacyService
        locked: SessionManager.locked
        place: networkService.internet === "full" ? networkService.ssid || "cable" : ""
        picker: (title, filters, done) => Live.NetworkSignIn.picking = { title, filters, done }
    }

    // Every style, also without a profile: phones and near devices
    NearService {
        id: nearService

        tr: Tr.tr
        security: securityService
        picker: (title, filters, done) => Live.NetworkSignIn.picking = { title, filters, done }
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
        }
    }

    Variants {
        model: ["1", "2"].includes(Quickshell.env("MUDA_SAFE")) && !SessionManager.locked ? Quickshell.screens : []

        SafeStrip {
            level: Quickshell.env("MUDA_SAFE")
        }
    }
}
