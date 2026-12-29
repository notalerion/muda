pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia
import Caelestia.Config
import Caelestia.I18n
import Caelestia.Services
import qs.services
import qs.modules.nexus.pages.styles
import qs.utils

// What the pages of a style show and change beyond the services every part gets:
// this computer, idle times, disks, updates, and tools of the system for the rest.
// Created with the first page that asks for it; nothing polls while no page is open.
Singleton {
    id: root

    readonly property string hostName: SysInfo.hostname
    readonly property string device: SysInfo.device
    // As the style calls it; the real one with showReal
    readonly property string osName: SysInfo.shownOs
    readonly property string osVersion: SysInfo.shownVersion
    readonly property string osBuild: SysInfo.shownBuild
    readonly property string graphics: SysInfo.graphics
    readonly property bool showReal: SysInfo.showReal

    function setShowReal(on: bool): void {
        SysInfo.showReal = on;
    }

    // The classic window, at one of its tabs: "name", "hardware", "advanced" or "remote"
    function systemProperties(tab: string): void {
        Quickshell.execDetached([`${Quickshell.env("MUDA_MODULES_ROOT") || Quickshell.shellPath("../modules")}/twins/open`, "system", `app:${tab}`]);
    }

    function icon(name: string): string {
        return Icons.apps.icon(name);
    }

    // Mouse, keyboard, copied text and files across computers
    readonly property var desk: SharedDesk

    // Computer name

    property string renameError: ""
    readonly property bool renaming: renameProc.running

    function isHostName(name: string): bool {
        return /^[A-Za-z0-9]([A-Za-z0-9-]{0,61}[A-Za-z0-9])?$/.test(name);
    }

    function rename(name: string): void {
        if (renaming || !isHostName(name))
            return;
        renameError = "";
        renameProc.command = ["hostnamectl", "set-hostname", "--", name];
        renameProc.wanted = name;
        renameProc.running = true;
    }

    Process {
        id: renameProc

        property string wanted

        onExited: code => { // qmllint disable signal-handler-parameters
            if (code === 0)
                SysInfo.hostname = wanted;
            else
                root.renameError = Tr.tr("The name was not changed.");
        }
    }

    // Idle times, in seconds; 0 is never

    // One time for both power sources; the Power page sets them apart (services.power.plans)

    function idleEntry(action: string): bool {
        const step = Power.stepOf(action);
        return step !== "" && (step !== "sleep" || Power.canSuspend);
    }

    function idleTime(action: string): int {
        return Power.plan[Power.stepOf(action)] ?? 0;
    }

    function setIdleTime(action: string, seconds: int): void {
        for (const source of ["ac", "battery"])
            Power.setPlan(source, Power.stepOf(action), seconds);
    }

    readonly property bool lockBeforeSleep: GlobalConfig.general.idle.lockBeforeSleep
    readonly property bool awakeWithAudio: GlobalConfig.general.idle.inhibitWhenAudio

    function setLockBeforeSleep(on: bool): void {
        GlobalConfig.general.idle.lockBeforeSleep = on;
    }

    function setAwakeWithAudio(on: bool): void {
        GlobalConfig.general.idle.inhibitWhenAudio = on;
    }

    // Effects

    readonly property bool animations: GlobalConfig.appearance.anim.durations.scale > 0
    readonly property bool transparency: GlobalConfig.appearance.transparency.blurEnabled

    function setAnimations(on: bool): void {
        GlobalConfig.appearance.anim.durations.scale = on ? 1 : 0;
    }

    // How long movements take: 1 as designed, 0 none
    readonly property real motionSpeed: GlobalConfig.appearance.anim.durations.scale

    function setMotionSpeed(scale: real): void {
        GlobalConfig.appearance.anim.durations.scale = Math.max(0, Math.min(3, scale));
    }

    function setTransparency(on: bool): void {
        GlobalConfig.appearance.transparency.blurEnabled = on;
    }

    // Notifications: how long one stays, in seconds; 0 is until it is closed

    readonly property int notificationTime: GlobalConfig.notifs.expire ? Math.round(GlobalConfig.notifs.defaultExpireTimeout / 1000) : 0
    readonly property bool notificationsOverFullscreen: Number(GlobalConfig.notifs.fullscreen) === NotifsFullscreen.On

    function setNotificationTime(seconds: int): void {
        if (seconds > 0)
            GlobalConfig.notifs.defaultExpireTimeout = seconds * 1000;
        GlobalConfig.notifs.expire = seconds > 0;
    }

    function setNotificationsOverFullscreen(on: bool): void {
        GlobalConfig.notifs.fullscreen = on ? NotifsFullscreen.On : NotifsFullscreen.Off;
    }

    // Media, volume and brightness keys; parts from 0 to 1

    readonly property real volumeStep: GlobalConfig.services.audioIncrement
    readonly property real brightnessStep: GlobalConfig.services.brightnessIncrement
    readonly property real maxVolume: GlobalConfig.services.maxVolume
    readonly property string player: GlobalConfig.services.defaultPlayer
    readonly property var players: Players.list.map(p => Players.getIdentity(p))

    function setVolumeStep(value: real): void {
        GlobalConfig.services.audioIncrement = value;
    }

    function setBrightnessStep(value: real): void {
        GlobalConfig.services.brightnessIncrement = value;
    }

    function setMaxVolume(value: real): void {
        GlobalConfig.services.maxVolume = value;
    }

    function setPlayer(name: string): void {
        GlobalConfig.services.defaultPlayer = name;
    }

    // About

    readonly property string avatar: SettingsKit.userAvatar
    readonly property string kernel: SysInfo.shownKernel
    readonly property string firmware: SysInfo.firmware
    readonly property string shellVersion: CUtils.version
    readonly property var software: [["Caelestia", CUtils.version], ["Quickshell", CUtils.quickshellVersion], ["Qt", CUtils.qtVersion]]
    readonly property string timeText: Time.format(Units.twelveHourClock ? "h:mm A" : "hh:mm")
    readonly property string dateText: Time.format("dddd, MMMM d")
    property string processor
    property string memory

    function copy(text: string): void {
        Quickshell.clipboardText = text;
    }

    FileView {
        path: "/proc/cpuinfo"
        onLoaded: root.processor = (text().match(/^model name\s*:\s*(.+)$/m)?.[1] ?? "").replace(/\((R|TM)\)/g, "")
    }

    FileView {
        path: "/proc/meminfo"
        // Firmware keeps a little for itself: the size bought is the next whole one
        onLoaded: root.memory = Tr.tr("%1 GB").arg(Math.ceil(Number(text().match(/^MemTotal:\s*(\d+)/m)?.[1] ?? 0) / 1048576))
    }

    // Styles. Call holdStyles(true) while they are shown

    property int styleHolders
    readonly property StylesBridge styles: styleLoader.item

    function holdStyles(on: bool): void {
        styleHolders = Math.max(0, styleHolders + (on ? 1 : -1));
    }

    LazyLoader {
        id: styleLoader

        active: root.styleHolders > 0

        StylesBridge {}
    }

    // Language and region

    readonly property string language: Tr.supportedLanguages.includes(Tr.language) ? Tr.language : ""
    readonly property var languages: [
        {
            text: Tr.tr("Auto"),
            value: ""
        },
        ...Tr.supportedLanguages.map(l => {
            const locale = Qt.locale(l);
            return {
                text: locale.name === "C" ? l : locale.nativeLanguageName || locale.name,
                value: l
            };
        })
    ]
    readonly property var regionKeys: ["clockFormat", "weatherUnits", "sensorUnits", "dataUnits"]

    function setLanguage(name: string): void {
        Tr.language = name;
    }

    function regionEntry(key: string): var {
        const degrees = [[Tr.tr("Auto"), TemperatureUnit.Auto], ["°C", TemperatureUnit.Celsius], ["°F", TemperatureUnit.Fahrenheit], ["K", TemperatureUnit.Kelvin]];
        const [icon, title, sub, list] = ({
                clockFormat: ["schedule", Tr.tr("Clock format"), Tr.tr("How times are shown"), [[Tr.tr("Auto"), ClockFormat.Auto], [Tr.tr("12-hour"), ClockFormat.TwelveHour], [Tr.tr("24-hour"), ClockFormat.TwentyFourHour]]],
                weatherUnits: ["globe", Tr.tr("Temperature"), Tr.tr("Units for weather temperatures"), degrees],
                sensorUnits: ["memory", Tr.tr("System temperatures"), Tr.tr("Units for CPU and GPU temperatures"), degrees],
                dataUnits: ["storage", Tr.tr("Data sizes"), Tr.tr("Units for data sizes and network speeds"), [[Tr.tr("Binary (KiB, MiB)"), DataUnit.Binary], [Tr.tr("Decimal (KB, MB)"), DataUnit.Decimal]]]
            })[key];
        return {
            icon,
            title,
            sub,
            value: Number(GlobalConfig.services[key]),
            choices: list.map(([text, value]) => ({
                        text,
                        value: Number(value)
                    }))
        };
    }

    function setRegion(key: string, value: int): void {
        GlobalConfig.services[key] = value;
    }

    // Screens

    readonly property var screens: Quickshell.screens.map(s => {
        const mon = Hypr.monitors.values.find(m => m.name === s.name);
        const ipc = mon?.lastIpcObject ?? {};
        return {
            name: s.name,
            model: s.model && s.model !== s.name ? s.model : "",
            width: ipc.width ?? s.width,
            height: ipc.height ?? s.height,
            x: s.x,
            y: s.y,
            shownWidth: s.width,
            shownHeight: s.height,
            refresh: Math.round(ipc.refreshRate ?? 0),
            scale: ipc.scale ?? 1,
            upright: s.height > s.width,
            brightness: Brightness.getMonitorForScreen(s)
        };
    })

    // Disks. Call holdDisks(true) while they are shown

    property int diskHolders
    readonly property var disks: [...Storage.disks].map(d => ({
                mount: d.mount,
                root: d.hasRoot,
                used: d.used,
                total: d.total,
                part: d.perc,
                text: Units.formatKibUsage(d.used, d.total)
            }))

    function holdDisks(on: bool): void {
        diskHolders = Math.max(0, diskHolders + (on ? 1 : -1));
    }

    ServiceRef {
        service: root.diskHolders > 0 ? Storage : null
    }

    // Updates: only looked for when asked

    property bool canUpdate
    property bool updatesChecked
    property bool updatesFailed
    property var updates: []
    property date lastUpdate: new Date(NaN)
    readonly property bool checkingUpdates: updateProc.running
    readonly property string lastUpdateText: isNaN(lastUpdate.getTime()) ? "" : Tr.tr("Last updated: %1").arg(lastUpdate.toLocaleDateString(Tr.locale, Locale.ShortFormat))

    function checkUpdates(): void {
        if (!canUpdate || updateProc.running)
            return;
        updatesFailed = false;
        updateProc.running = true;
    }

    function installUpdates(): void {
        AppRun.role("terminal", ["-e", "sudo", "pacman", "-Syu"]);
    }

    Process {
        id: updateProc

        command: ["checkupdates", "--nocolor"]
        stdout: StdioCollector {
            id: updateText
        }
        onExited: code => { // qmllint disable signal-handler-parameters
            // 2: nothing to do
            root.updatesFailed = code !== 0 && code !== 2;
            root.updatesChecked = !root.updatesFailed;
            root.updates = code === 0 ? updateText.text.trim().split("\n").filter(Boolean).map(line => {
                const [name, from, , to] = line.split(" ");
                return {
                    name,
                    from,
                    to
                };
            }) : [];
        }
    }

    // Tools of the system: a row that needs one is there only with it

    property var tools: []

    function hasTool(name: string): bool {
        return tools.includes(name);
    }

    function openTool(name: string): void {
        if (hasTool(name))
            AppRun.start(name.startsWith("kcm_") ? ["kcmshell6", name] : [name], "");
    }

    Process {
        running: true
        environment: ({
                LC_ALL: "C"
            })
        command: ["sh", "-c", `
            for t in checkupdates pavucontrol; do command -v "$t" >/dev/null && echo "$t"; done
            [ -d /var/lib/pacman/local ] && echo "updated $(stat -c %Y /var/lib/pacman/local)"
            command -v kcmshell6 >/dev/null && kcmshell6 --list 2>/dev/null | sed -n 's/^\\(kcm_[a-z0-9_-]*\\) .*/\\1/p'
            true`]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.trim().split("\n");
                const stamp = lines.find(l => l.startsWith("updated "));
                if (stamp)
                    root.lastUpdate = new Date(Number(stamp.split(" ")[1]) * 1000);
                root.tools = lines.filter(l => !l.startsWith("updated "));
                root.canUpdate = root.tools.includes("checkupdates");
            }
        }
    }

    // Apps. The rest of what a page needs, such as size, date and file types, comes from apps.py

    readonly property var apps: {
        const service = SettingsKit.services?.apps;
        return [...DesktopEntries.applications.values].map(e => ({
                    id: e.id,
                    name: service?.identity(e.id).name || e.name,
                    comment: e.comment || e.genericName,
                    picture: service?.iconFor(e.id) ?? Icons.appPicture(e.id),
                    command: [...e.command],
                    categories: [...e.categories],
                    pinned: Strings.testRegexList(GlobalConfig.launcher.favouriteApps, e.id),
                    hidden: Strings.testRegexList(GlobalConfig.launcher.hiddenApps, e.id)
                })).sort((a, b) => a.name.localeCompare(b.name));
    }
    // id: { kind: package, flatpak or own; package, version, size, date, url, file }
    property var appInfo: ({})
    // [{ type, link, ends, app, apps }]
    property var fileTypes: []
    // null: nobody can tell, the task manager module is not there
    property var startupApps: null
    property string appsError: ""
    readonly property bool appsReady: fileTypes.length > 0 || Object.keys(appInfo).length > 0
    readonly property bool appsBusy: appProc.running

    function app(id: string): var {
        return apps.find(a => a.id === id) ?? null;
    }

    function dayText(seconds: real, whole: bool): string {
        return new Date(seconds * 1000).toLocaleDateString(Tr.locale, whole ? Locale.LongFormat : Locale.ShortFormat);
    }

    function desktopEntry(id: string): DesktopEntry {
        return DesktopEntries.byId(id);
    }

    function readApps(): void {
        rolesProc.ask(["roles"]);
        appProc.ask(["info"]);
    }

    function setDefaultApp(id: string, types: var): void {
        appProc.ask(["default", id, ...types]);
    }

    function readStartup(): void {
        startupProc.ask(["startup"]);
    }

    function setStartup(id: string, on: bool): void {
        startupProc.ask(["startup", id, on ? "on" : "off"]);
    }

    // An entry that matches by a pattern of the config file cannot be taken out here
    function canSwitchApp(list: string, id: string): bool {
        const all = GlobalConfig.launcher[list];
        return all.includes(id) || !Strings.testRegexList(all, id);
    }

    function switchApp(list: string, id: string, on: bool): void {
        const others = GlobalConfig.launcher[list].filter(a => a !== id);
        GlobalConfig.launcher[list] = on ? [...others, id] : others;
    }

    function setAppPinned(id: string, on: bool): void {
        switchApp("favouriteApps", id, on);
    }

    function setAppHidden(id: string, on: bool): void {
        switchApp("hiddenApps", id, on);
    }

    // Opens a terminal, where the package manager lists what goes, asks, and wants the password
    function canUninstall(id: string): bool {
        const facts = appInfo[id];
        return Boolean(facts) && facts.kind !== "own" && /^[A-Za-z0-9@_+][A-Za-z0-9@._+-]*$/.test(facts.package);
    }

    function uninstall(id: string): void {
        if (!canUninstall(id))
            return;
        const facts = appInfo[id];
        const command = facts.kind === "flatpak" ? ["flatpak", "uninstall", facts.package] : ["sudo", "pacman", "-Rs", "--", facts.package];
        AppRun.role("terminal", ["-e", ...command]);
    }

    // Jobs and the programs for them: { app, apps, kind, chosen, before, get: [{ name, package }] }
    property var roles: ({})
    // The one whose page is open
    property string openedRole: ""

    // id "": back to what was before the first choice
    function setRole(role: string, id: string): void {
        const kind = roles[role]?.kind ?? "";
        if (id === "") {
            const before = roles[role]?.before ?? [];
            if (kind !== "" && before.length > 0)
                GlobalConfig.general.apps[kind] = before;
            appProc.ask(["role", role]);
            return;
        }
        const now = kind !== "" ? JSON.stringify([...GlobalConfig.general.apps[kind]]) : "[]";
        if (kind !== "")
            setShellApp(kind, id);
        appProc.ask(["role", role, id, now]);
    }

    function roleApp(role: string): string {
        const facts = roles[role];
        return (facts?.kind ? shellApp(facts.kind) : "") || (facts?.app ?? "");
    }

    // Opens a terminal, where the package manager asks and wants the password
    function getProgram(name: string): void {
        if (/^[a-z0-9@_+][a-z0-9@._+-]*$/.test(name))
            AppRun.role("terminal", ["-e", "sudo", "pacman", "-S", "--needed", "--", name]);
    }

    // The programs that the shell itself opens: terminal, explorer, audio, playback
    function shellApp(kind: string): string {
        const now = [...GlobalConfig.general.apps[kind]];
        return apps.find(a => a.command.join(" ") === now.join(" "))?.id ?? apps.find(a => a.command[0] === now[0])?.id ?? "";
    }

    function shellAppText(kind: string): string {
        return [...GlobalConfig.general.apps[kind]].join(" ");
    }

    function setShellApp(kind: string, id: string): void {
        const command = app(id)?.command ?? [];
        if (command.length > 0)
            GlobalConfig.general.apps[kind] = command;
    }

    component AppsProcess: Process {
        id: proc

        property var waiting: []

        signal answered(data: var)

        function ask(args: var): void {
            if (running) {
                waiting = [...waiting, args];
                return;
            }
            command = ["python3", "-I", Quickshell.shellPath("modules/nexus/apps.py"), ...args];
            running = true;
        }

        stdout: StdioCollector {
            // On an error nothing is printed
            onStreamFinished: {
                if (text !== "")
                    proc.answered(JSON.parse(text));
            }
        }
        onExited: code => { // qmllint disable signal-handler-parameters
            root.appsError = code === 0 ? "" : Tr.tr("That did not work.");
            const [next, ...later] = waiting;
            waiting = later;
            if (next)
                Qt.callLater(ask, next);
        }
    }

    AppsProcess {
        id: appProc

        onAnswered: data => {
            root.appInfo = data.apps;
            root.fileTypes = data.types;
            root.roles = data.roles;
            if (command[3] === "role")
                SettingsKit.services?.apps?.reloadChoice?.();
        }
    }

    AppsProcess {
        id: rolesProc

        onAnswered: data => root.roles = data.roles
    }

    AppsProcess {
        id: startupProc

        onAnswered: data => root.startupApps = data
    }
}
