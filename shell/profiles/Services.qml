pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Caelestia.Config
import Caelestia.I18n
import Caelestia.Scheme
import Caelestia.Services
import qs.components
import qs.services as Live
import qs.utils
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
    required property var chooseStyle
    required property var listStyles
    readonly property bool wantsUptime: systemService.wantsUptime

    readonly property alias profile: profileService
    readonly property alias accent: accentService
    readonly property alias clock: clockService
    readonly property alias wm: wmService
    readonly property alias apps: appsService
    readonly property alias session: sessionService
    readonly property alias audio: audioService
    readonly property var brightness: Live.Brightness
    readonly property alias displays: displaysService
    readonly property alias rotation: rotationService
    readonly property alias roomLight: roomLightService
    readonly property alias chargerSide: chargerSideService
    readonly property alias network: networkService
    readonly property alias dataUse: dataUseService
    readonly property alias bluetooth: bluetoothService
    readonly property var power: Live.Power
    readonly property alias battery: batteryService
    readonly property alias batteryUse: batteryUseService
    readonly property alias notifications: notificationsService
    readonly property var media: Live.Players
    readonly property alias system: systemService
    readonly property alias nightLight: nightLightService
    readonly property alias tray: trayService
    readonly property alias taskbar: taskbarService
    readonly property alias polkit: polkitService
    readonly property alias asks: asksService
    readonly property alias offers: offersService
    readonly property alias twice: twiceService
    readonly property alias wallpaper: wallpaperService
    readonly property alias i18n: i18nService
    readonly property alias capture: captureService
    readonly property alias codes: codesService
    readonly property var weather: Live.Weather
    readonly property alias files: filesService
    readonly property alias clipboard: clipboardService
    readonly property alias run: runService
    readonly property alias hotspot: hotspotService
    readonly property alias multitasking: multitaskingService
    readonly property alias switcher: switcherService
    readonly property alias overview: overviewService
    readonly property alias elsewhere: elsewhereService
    readonly property alias emoji: emojiService
    readonly property alias layouts: layoutsService
    readonly property alias shortcuts: shortcutsService
    readonly property alias menuGrab: menuGrabService
    readonly property alias magnifier: magnifierService
    readonly property alias fullScreens: fullScreensService
    readonly property alias allKeys: allKeysService
    readonly property alias access: accessService
    readonly property alias timelang: timelangService
    readonly property alias fonts: fontsService
    readonly property alias terminal: terminalService
    readonly property alias privacy: privacyService
    readonly property alias internet: internetService
    readonly property alias security: securityService
    readonly property alias near: nearService
    readonly property alias programData: programDataService
    readonly property alias rights: rightsService
    readonly property alias startups: startupsService
    readonly property alias devices: devicesService
    readonly property alias bins: binsService
    readonly property alias printers: printersService
    readonly property alias scanner: scannerService
    readonly property alias cast: castService
    readonly property alias inputs: inputsService
    readonly property alias storage: storageService
    readonly property alias sound: soundService
    readonly property alias microphone: microphoneService
    readonly property alias talkKey: talkKeyService
    readonly property alias silentMicrophone: silentMicrophoneService
    readonly property alias cleaner: cleanerService
    readonly property alias together: togetherService
    readonly property alias headset: headsetService
    readonly property alias telephoneSound: telephoneSoundService
    readonly property alias unheard: unheardService
    readonly property alias soundNames: soundNamesService
    readonly property alias camera: cameraService
    readonly property alias sounds: soundsService
    readonly property alias equaliser: equaliserService
    readonly property alias disks: disksService
    readonly property alias care: careService
    readonly property alias diagnostics: diagnosticsService
    readonly property alias gamepads: gamepadsService
    readonly property alias known: knownService
    readonly property alias accounts: accountsService
    readonly property alias walkAway: walkAwayService
    readonly property alias deviceKeys: deviceKeysService
    readonly property alias hardware: hardwareService
    readonly property alias updates: updatesService
    readonly property alias widgets: widgetsService
    readonly property alias calendar: calendarService
    readonly property alias setups: setupsService
    readonly property alias search: searchService
    readonly property alias pages: pagesService
    readonly property alias firstStart: firstStartService
    readonly property alias moveIn: moveInService
    readonly property alias whatsNew: whatsNewService
    readonly property alias openAgain: openAgainService
    readonly property alias closedWindows: closedWindowsService
    readonly property alias programPlaces: programPlacesService
    readonly property alias touch: touchService
    readonly property alias games: gamesService
    readonly property var cards: Cards
    readonly property alias share: shareService

    Kept {
        id: pinsKept

        name: "profile-pins"
        folder: Paths.state
        standards: ({ pinnedBar: appsService.firstPins, pinnedTray: [] })
    }

    ProfileService {
        id: profileService
    }

    // Without a style the shell has a light switch of its own
    readonly property string programMode: root.active ? profileService.mode : Colours.mode === ColoursImpl.Light ? "light" : "dark"

    TerminalService {
        id: terminalService

        modules: root.modules
    }

    AccentService {
        id: accentService

        profile: root.active ? profileService.name : ""
        mode: profileService.mode
    }

    readonly property var plainHours: GlobalConfig.services.clockFormat === ClockFormat.Auto ? "region" : GlobalConfig.services.clockFormat === ClockFormat.TwelveHour

    ClockService {
        id: clockService

        active: root.active || widgetsService.wanted
        form: root.active && taskbarService.get("hours12") !== "region" ? taskbarService.get("hours12") : root.plainHours
        setForm: form => {
            GlobalConfig.services.clockFormat = form === "region" ? ClockFormat.Auto : form ? ClockFormat.TwelveHour : ClockFormat.TwentyFourHour;
            taskbarService.set("hours12", form);
        }
    }

    WmService {
        id: wmService

        active: root.active
        listed: taskbarService.get("programs") || shareService.open
        appsHost: appsService
        barBlur: taskbarService.blur
    }

    AppsService {
        id: appsService

        mode: profileService.mode
        active: root.active
        sessionHost: sessionService
        closedHost: closedWindowsService
        keysHost: shortcutsService
        pins: pinsKept
    }

    ShareService {
        id: shareService

        wm: wmService
        apps: appsService
    }

    SessionService {
        id: sessionService

        lockHost: root.lockHost
    }

    AudioService {
        id: audioService
    }

    DisplaysService {
        id: displaysService

        elsewhere: elsewhereService
        waiting: knownService.question !== null || displaysService.list.some(s => !(s.key in (knownService.kept.screens ?? {})))
        styleHolds: root.tokens?.holdWindows ?? true
        formerMain: String(pinsKept.stored?.taskbar?.mainScreen ?? "")
    }

    RotationService {
        id: rotationService

        displays: displaysService
    }

    RoomLightService {
        id: roomLightService

        lidClosed: displaysService.lidClosed
    }

    ChargerSideService {
        id: chargerSideService

        roomLight: roomLightService
        displays: displaysService
    }

    // Every style, also without a profile
    FirstStartService {
        id: firstStartService
    }

    WhatsNewService {
        id: whatsNewService

        firstStart: firstStartService
        occupied: knownService.question !== null || notificationsService.dnd || Live.Notifs.hasFullscreen()
        ways: ({
                page: name => sessionService.openSettings(name),
                program: role => sessionService.execApp(role),
                report: () => diagnosticsService.ask()
            })
    }

    OpenAgainService {
        id: openAgainService

        apps: appsService
        system: systemService
        notifications: notificationsService
        style: root.active ? profileService.name : "none"
        switchStyle: root.chooseStyle
    }

    ClosedWindowsService {
        id: closedWindowsService

        apps: appsService
        again: openAgainService
    }

    ProgramPlacesService {
        id: programPlacesService

        wm: wmService
        apps: appsService
        taskbar: taskbarService
        displays: displaysService
    }

    TouchService {
        id: touchService

        usual: root.tokens?.swipes ?? ({})
    }

    GamesService {
        id: gamesService
    }

    NetworkService {
        id: networkService

        shut: Boolean(securityService.system.killswitch)
        guarded: networkService.shut || Boolean(securityService.state.links)
        onListWanted: sessionService.openSettings("wifi")
        lastWay: lastWayService
    }

    VpnWatch {
        network: networkService
        security: securityService
    }

    DataUseService {
        id: dataUseService
    }

    BluetoothService {
        id: bluetoothService

        lastWay: lastWayService
    }

    LastWay {
        id: lastWayService

        bluetooth: bluetoothService
        network: networkService
        hanging: inputsService.onlyBluetooth
    }

    Binding {
        target: Live.Power
        property: "clock"
        value: clockService
    }

    Binding {
        target: Live.Power
        property: "hardware"
        value: hardwareService
    }

    // For every style, also without a profile
    BatteryService {
        id: batteryService
    }

    BatteryUseService {
        id: batteryUseService

        apps: appsService
        clock: clockService
        choices: Live.Power.choices
        panel: roomLightService.monitor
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

        clock: clockService
        displays: displaysService
        active: root.active
        recording: captureService.recording
        sharing: privacyService.using.some(u => u.kind === "screen")
        playing: gamesService.playing && gamesService.during.quiet
    }

    NightLightService {
        id: nightLightService

        clock: clockService
    }

    SystemService {
        id: systemService

        night: nightLightService
        zoomHost: magnifierService
        screens: displaysService
        active: root.active || widgetsService.wanted
    }

    TrayService {
        id: trayService

        active: root.active
        pins: pinsKept
    }

    ProgramSound {
        id: programSound

        active: wmService.lists
    }

    TaskbarService {
        id: taskbarService

        sound: programSound
        clock: clockService
        zoneNames: timelangService.clockNames
        usual: root.tokens?.taskbar ?? ({})

        displays: displaysService
        wm: wmService
        wallpaper: wallpaperService
        apps: appsService
        multitasking: multitaskingService
        notifications: notificationsService
        files: filesService
        former: pinsKept
    }

    PolkitService {
        id: polkitService

        hostActive: root.active
        hasPolkitSlot: root.hasPolkitSlot
    }

    OffersService {
        id: offersService
    }

    TwiceService {
        id: twiceService
    }

    AsksService {
        id: asksService

        apps: appsService
    }

    WallpaperService {
        id: wallpaperService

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
        cast: castService
        onPictured: soundsService.play("picture")
        onCodesRead: (codes, letters) => codesService.show(codes, letters)
        onCodesUnread: nothing => codesService.offer(nothing)
    }

    CodesService {
        id: codesService

        network: networkService
        openLink: link => notificationsService.openLink(link)
    }

    readonly property bool showsWeather: root.active || widgetsService.wanted
    onShowsWeatherChanged: {
        if (root.showsWeather)
            Live.Weather.reload();
    }

    FilesService {
        id: filesService

        style: root.active ? profileService.name : "default"
        usual: root.active ? root.tokens?.desktop ?? ({}) : { showIcons: false }
        binsElsewhere: binsService.count
    }

    ClipboardService {
        id: clipboardService
    }

    RunService {
        id: runService
    }

    HotspotService {
        id: hotspotService

        active: root.active
    }

    MultitaskingService {
        id: multitaskingService
    }

    ElsewhereService {
        id: elsewhereService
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

        apps: appsService
    }

    SoundsService {
        id: soundsService

        sets: root.tokens?.sounds ?? ["ocean"]
        hasOutput: Boolean(Live.Audio.sink)
        quiet: event => Live.Notifs.quiet || (event === "notice" ? !Live.Notifs.reachesFreeScreen : Live.Notifs.hasFullscreen()) || soundsService.microphoneInUse()
        microphoneInUse: () => privacyService.using.some(u => u.kind === "microphone")
    }

    Connections {
        target: Live.Sounds

        function onHappened(event: string): void {
            soundsService.play(event);
        }

        function onHappenedThroughQuiet(event: string): void {
            soundsService.play(event, true);
        }
    }

    DevicesService {
        id: devicesService

        apps: appsService
        onChanged: added => soundsService.play(added ? "added" : "removed")
        onUsbChanged: walkAwayService.readUsb()
        asksBeforeEject: binsService.asksBeforeEject
    }

    BinsService {
        id: binsService

        drives: Live.Notifs.shortage.bins
        plugged: devicesService.drives
        titleOf: devicesService.title
    }

    PrintersService {
        id: printersService

        openQueue: () => sessionService.openSettings("printers")
        security: securityService
    }

    ScannerService {
        id: scannerService
    }

    CastService {
        id: castService

        network: networkService.name
    }

    InputsService {
        id: inputsService

        swipes: touchService.swipes
        folded: rotationService.folded
        overBluetooth: bluetoothService.mayPress
    }

    DeviceKeysService {
        id: deviceKeysService

        inputs: inputsService
        network: networkService
        layouts: layoutsService
        apps: appsService
        shortcuts: shortcutsService
    }

    // Every style, also without a profile: lights and fans
    HardwareService {
        id: hardwareService

        style: root.active ? profileService.name : "default"
        accent: accentService.value || Colours.palette.primary.toString()
        stylePalette: root.tokens?.lights === "accent" ? [accent, Qt.lighter(accent, 1.6).toString(), Qt.darker(accent, 2.2).toString()] : root.tokens?.lights ?? [Colours.palette.primary, Colours.palette.tertiary, Colours.palette.secondary].map(c => c.toString())
    }

    // Every style, also without a profile
    PagesService {
        id: pagesService
    }

    SearchService {
        id: searchService
    }

    // Every style, also without a profile
    WidgetsService {
        id: widgetsService

        services: root
    }

    CalendarService {
        id: calendarService

        engine: widgetsService.engine
    }

    // Every style, also without a profile: what the user arranged, by name
    SetupsService {
        id: setupsService

        services: root
        style: root.active ? profileService.name || "default" : "default"
        layout: String(root.tokens?.desktopWidgets ?? (Wallpapers.newcomer ? root.tokens?.firstWidgets : "") ?? "")
        themes: root.listStyles
    }

    MoveInService {
        id: moveInService

        services: root
    }

    OldProgramsService {
        id: oldProgramsService

        again: openAgainService
        closedWindows: closedWindowsService
    }

    UpdatesService {
        id: updatesService

        stillOld: oldProgramsService
        clock: clockService
    }

    StorageService {
        id: storageService

        whereBins: binsService.where
    }

    DisksService {
        id: disksService
    }

    CareService {
        id: careService

        clock: clockService
        storage: storageService
        openTasks: () => sessionService.execApp("taskManager")
    }

    // Every style, also without a profile
    DiagnosticsService {
        id: diagnosticsService

        clock: clockService
        style: root.active ? profileService.name : "default"
        firstStart: firstStartService
        occupied: whatsNewService.open || whatsNewService.unseen || notificationsService.dnd || Live.Notifs.hasFullscreen()
    }

    SoundService {
        id: soundService

        audio: audioService
    }

    MicrophoneService {
        id: microphoneService

        audio: audioService
        cleaner: cleanerService
    }

    OtherMicrophone {
        audio: audioService
    }

    SilentMicrophone {
        id: silentMicrophoneService

        audio: audioService
        shortcuts: shortcutsService
        deviceKeys: deviceKeysService
        ownRecording: privacyService.ownRecording
        nameOf: privacyService.nameOf
    }

    Fallen {
        apps: appsService
        session: sessionService
    }

    TalkKey {
        id: talkKeyService
    }

    CleanerService {
        id: cleanerService

        audio: audioService
    }

    TogetherService {
        id: togetherService

        audio: audioService
        names: soundNamesService
    }

    // Every style, also without a profile
    HeadsetService {
        id: headsetService

        audio: audioService
    }

    TelephoneSoundService {
        id: telephoneSoundService

        bluetooth: bluetoothService
    }

    SoundNamesService {
        id: soundNamesService

        displays: displaysService.list
        screens: knownService.screens
        watched: soundService.holders > 0 || unheardService.holders > 0 || equaliserService.wanted
    }

    UnheardService {
        id: unheardService

        audio: audioService
        sound: soundService
        names: soundNamesService
        together: togetherService
    }

    // Every style, also without a profile
    EqualiserService {
        id: equaliserService

        names: soundNamesService
    }

    GamepadsService {
        id: gamepadsService
    }

    OpenersService {}

    AccountsService {
        id: accountsService

        onPictureChanged: Live.UserPicture.refresh()
    }

    WalkAwayService {
        id: walkAwayService

        bluetooth: bluetoothService
        session: sessionService
    }

    MenuGrabService {
        id: menuGrabService
    }

    AllKeysService {
        id: allKeysService

        shortcuts: shortcutsService
    }

    FullScreensService {
        id: fullScreensService

        shortcuts: shortcutsService
    }

    MagnifierService {
        id: magnifierService

        shortcuts: shortcutsService
    }

    AccessService {
        id: accessService

        notifications: notificationsService
    }

    TimeLanguageService {
        id: timelangService

        place: networkService.internet === "full" ? networkService.ssid || "cable" : ""
    }

    FontsService {
        id: fontsService
    }

    InternetService {
        id: internetService

        updates: updatesService
        diagnostics: diagnosticsService
        timelang: timelangService
    }

    PrivacyService {
        id: privacyService

        pamDir: Quickshell.shellPath("assets/pam.d")
        ownRecording: captureService.ownRecording || captureService.replaying
        nameOf: app => appsService.identity(app)?.name || app
    }

    CameraService {
        id: cameraService

        using: privacyService.using
        nameOf: privacyService.nameOf
        lookWho: () => privacyService.look()
    }

    Connections {
        target: Live.Notifs

        function onCleared(): void {
            diagnosticsService.did("cleared", "notifications");
        }
    }

    Connections {
        target: Live.Notifs.shortage

        function onFaultFound(place: string): void {
            if (!devicesService.takesFault(place))
                Live.Notifs.shortage.tellFault(place);
        }

        function onRoomWanted(): void {
            sessionService.openSettings("storage");
        }

        function onCameraTurned(): void {
            privacyService.lookSoon();
        }
    }

    SecurityService {
        id: securityService

        privacy: privacyService
        place: networkService.internet === "full" ? networkService.ssid || "cable" : ""
    }

    // Every style, also without a profile: phones and near devices
    NearService {
        id: nearService

        security: securityService
        bluetoothOn: bluetoothService.enabled
    }

    ProgramDataService {
        id: programDataService
    }

    RightsService {
        id: rightsService
    }

    StartupsService {
        id: startupsService
    }

    // Every style, also without a profile: what goes with each screen, place and device
    KnownService {
        id: knownService

        displays: displaysService
        night: nightLightService
        taskbar: taskbarService
        brightness: Live.Brightness
        roomLight: roomLightService
        chargerSide: chargerSideService
        wallpaper: wallpaperService
        power: Live.Power
        battery: batteryService
        printers: printersService
        inputs: inputsService
    }

    OpenedPart {
        asked: Live.Leaving.state === "asking" && !SessionManager.locked
        file: Qt.resolvedUrl("services/StillOpen.qml")
        given: ({ apps: appsService })
    }

    OpenedPart {
        asked: Live.Later.state === "counting" && !SessionManager.locked
        file: Qt.resolvedUrl("services/LaterCount.qml")
    }

    OpenedPart {
        asked: knownService.question !== null && !SessionManager.locked
        file: Qt.resolvedUrl("services/NewScreen.qml")
        given: ({ known: knownService })
    }

    OpenedPart {
        readonly property string level: Quickshell.env("MUDA_SAFE") ?? ""

        asked: ["1", "2"].includes(level) && !SessionManager.locked
        file: Qt.resolvedUrl("services/SafeStrip.qml")
        given: ({ level, shortcuts: shortcutsService })
    }
}
