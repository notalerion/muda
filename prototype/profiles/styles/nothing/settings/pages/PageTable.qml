// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick

// Settings pages that only this style has (files beside this one); numbers from 1000 on
QtObject {
    id: root

    property var kit: null

    readonly property int homePage: -1
    // replaces: icon of the page of the shell whose place it takes; category: as in PageRegistry;
    // shared: a page written once for all styles, in shell/modules/nexus/pages
    readonly property var own: [
        { index: 1002, name: "bluetooth", shared: "BluetoothPage.qml", word: root.kit.tr("Devices") ?? "Devices", label: root.kit.tr("Bluetooth") ?? "Bluetooth", icon: "bluetooth", replaces: "devices_other", category: "connectivity", description: "devices headphones mouse keyboard pair" },
        { index: 1003, name: "network", shared: "NetworkPage.qml", word: root.kit.tr("Network") ?? "Network", label: root.kit.tr("Network") ?? "Network", icon: "wifi", replaces: "wifi", category: "connectivity", description: "wi-fi wifi cable ethernet vpn airplane address dns" },
        { index: 1006, name: "accounts", shared: "AccountsPage.qml", word: root.kit.tr("Accounts") ?? "Accounts", label: root.kit.tr("Accounts") ?? "Accounts", icon: "person", replaces: "account_circle", category: "system", description: "user photo picture name email password sign-in automatic administrator add remove" },
        { index: 1024, name: "sound", shared: "AudioPage.qml", word: root.kit.tr("Audio") ?? "Audio", label: root.kit.tr("Sound") ?? "Sound", icon: "volume_up", replaces: "volume_up", category: "connectivity", description: "volume mixer output input microphone balance test app" },
        { index: 1048, name: "controllers", shared: "hardware/ControllersPage.qml", word: root.kit.tr("Gamepads") ?? "Gamepads", label: root.kit.tr("Controllers") ?? "Controllers", icon: "games", category: "connectivity", description: "game controller gamepad joystick test vibration battery" },
        { index: 1086, name: "special-keys", shared: "hardware/SpecialKeysPage.qml", word: root.kit.tr("Keys") ?? "Keys", label: root.kit.tr("Special keys") ?? "Special keys", icon: "keyboard", category: "system", description: "special keys keyboard macro shortcut fn row layout" },
        { index: 1082, name: "hardware", shared: "hardware/MachinePage.qml", word: root.kit.tr("Fans") ?? "Fans", label: root.kit.tr("Fans") ?? "Fans", icon: "speed", category: "system", description: "fan quiet performance temperature curve cooling device support add driver laptop" },
        { index: 1081, name: "lights", shared: "hardware/LightsPage.qml", word: root.kit.tr("Lights") ?? "Lights", label: root.kit.tr("Lights") ?? "Lights", icon: "lightbulb", category: "system", description: "keyboard light rgb colour effect zone brightness backlight" },
        { index: 1009, name: "accessibility", shared: "wallandstyle/TextPage.qml", word: root.kit.tr("Text") ?? "Text", label: root.kit.tr("Text and pointer") ?? "Text and pointer", icon: "text_size", category: "appearance", description: "text size bigger letters fonts of programs mouse pointer cursor" },
        { index: 1020, name: "display", shared: "DisplayPage.qml", word: root.kit.tr("Display") ?? "Display", label: root.kit.tr("Display") ?? "Display", icon: "monitor", replaces: "monitor", category: "system", description: "screen resolution refresh rate scale orientation rotate arrange night light brightness" },
        { index: 1023, name: "storage", shared: "hardware/StoragePage.qml", word: root.kit.tr("Storage") ?? "Storage", label: root.kit.tr("Storage") ?? "Storage", icon: "hard_drive", category: "system", description: "disk drive partition space temporary files clean recycle bin mount usb" },
        { index: 1100, name: "care", shared: "CarePage.qml", word: root.kit.tr("Care") ?? "Care", label: root.kit.tr("Care") ?? "Care", icon: "build", replaces: "healing", category: "system", description: "backup copy restore previous versions repair problem wrong troubleshoot sound network bluetooth printer screen updates slow" },
        { index: 1079, name: "known", shared: "services/KnownPage.qml", word: root.kit.tr("Places") ?? "Places", label: root.kit.tr("Places") ?? "Places", icon: "bookmark", category: "connectivity", description: "known screens places monitor projector tv home school work dock sound device export" },
        { index: 1022, name: "power", shared: "PowerPage.qml", word: root.kit.tr("Power") ?? "Power", label: root.kit.tr("Power") ?? "Power", icon: "power", replaces: "coffee", category: "system", description: "screen off lock sleep hibernate battery lid button keep awake" },
        { index: 1054, name: "taskbar", file: "BarPage.qml", word: root.kit.tr("Bar") ?? "Bar", label: root.kit.tr("Bar") ?? "Bar", icon: "dock_to_bottom", category: "appearance", description: "taskbar clock seconds transparent floating height" },
        { index: 1051, name: "colors", file: "ColorsPage.qml", word: root.kit.tr("Colors") ?? "Colors", label: root.kit.tr("Colors") ?? "Colors", icon: "palette", category: "appearance", description: "accent color colour acento cor red" },
        { index: 1055, name: "fonts", shared: "fonts/FontsPage.qml", word: root.kit.tr("Fonts") ?? "Fonts", label: root.kit.tr("Fonts") ?? "Fonts", icon: "font", category: "appearance", description: "font install remove preview letters" },
        { index: 1043, name: "startup", shared: "apps/StartupApps.qml", word: root.kit.tr("Startup") ?? "Startup", label: root.kit.tr("Startup apps") ?? "Startup apps", icon: "play_circle", category: "system", description: "apps programs start by themselves startup autostart sign in" },
        { index: 1090, name: "date-time", shared: "language/DateTimePage.qml", word: root.kit.tr("Time") ?? "Time", label: root.kit.tr("Date & time") ?? "Date & time", icon: "schedule", category: "system", description: "clock time zone sync calendar seconds" },
        { index: 1056, name: "language", shared: "LanguageAndRegion.qml", word: root.kit.tr("Region") ?? "Region", label: root.kit.tr("Language & region") ?? "Language & region", icon: "globe", replaces: "globe", category: "system", description: "language keyboard country format units temperature" },
        { index: 1011, name: "updates", shared: "UpdatesPage.qml", word: root.kit.tr("Updates") ?? "Updates", label: root.kit.tr("System update") ?? "System update", icon: "update", replaces: "update", category: "system", description: "update version restore point go back firmware history packages" },
        { index: 1010, name: "privacy", shared: "PrivacyPage.qml", word: root.kit.tr("Privacy") ?? "Privacy", label: root.kit.tr("Privacy") ?? "Privacy", icon: "security", replaces: "shield", category: "system", description: "recent files camera microphone screen recording permission passwords keyring credentials" },
        { index: 1130, name: "again", shared: "AgainPage.qml", word: root.kit.tr("Sets") ?? "Sets", label: root.kit.tr("Open again & sets") ?? "Open again & sets", icon: "history", replaces: "history", category: "system", description: "restore windows after restart session study work game set first start setup questions" },
        { index: 1131, name: "games", shared: "GamesPage.qml", word: root.kit.tr("Games") ?? "Games", label: root.kit.tr("Games") ?? "Games", icon: "games", replaces: "stadia_controller", category: "system", description: "library steam epic gog lutris minecraft covers performance quiet" },
        { index: 1132, name: "touch", shared: "TouchPage.qml", word: root.kit.tr("Gestures") ?? "Gestures", label: root.kit.tr("Swipes & hot corners") ?? "Swipes & hot corners", icon: "mouse", replaces: "swipe", category: "system", description: "gesture three four fingers touchpad corner screen edge" },
        { index: 1096, name: "diagnostics", shared: "privacy/DiagnosticsPage.qml", word: root.kit.tr("Health") ?? "Health", label: root.kit.tr("Diagnostics") ?? "Diagnostics", icon: "speed", category: "system", description: "errors crash log performance memory processor report bug telemetry" },
        { index: 1095, name: "security", shared: "SecurityPage.qml", word: root.kit.tr("Security") ?? "Security", label: root.kit.tr("Security") ?? "Security", icon: "lock", replaces: "security", category: "system", description: "tunnel vpn firewall kill switch private strict mode leak vault" }
    ]

    function page(idx: int): var {
        return root.own.find(p => p.index === idx) ?? null;
    }

    function pageUrl(idx: int): string {
        const p = root.page(idx);
        return p ? Qt.resolvedUrl(p.file).toString() : "";
    }

    function pageIndex(name: string): int {
        return root.own.find(p => p.name === name)?.index ?? ({ backup: 1100, versions: 1100, repair: 1100, printers: 1002, audio: 1024, "volume-mixer": 1024, "sign-in-options": 1006, battery: 1022, wifi: 1003, devices: 1002, time: 1090, region: 1056, activity: 1010, "app-access": 1010, credentials: 1010, temporary: 1023, font: 1055, recovery: 1011 })[name] ?? -1;
    }

    function pageTitle(idx: int): string {
        return root.page(idx)?.label ?? "";
    }

    readonly property var shellWords: ({
        palette: root.kit.tr("Look") ?? "Look",
        extension: root.kit.tr("Plugins") ?? "Plugins",
        dock_to_bottom: root.kit.tr("Panels") ?? "Panels",
        widgets: root.kit.tr("Styles") ?? "Styles",
        devices: root.kit.tr("Desk") ?? "Desk",
        hard_drive: root.kit.tr("Input") ?? "Input",
        smartphone: root.kit.tr("Phone") ?? "Phone"
    })

    function navPages(): var {
        return root.own.map(p => ({
                    origIndex: p.index,
                    label: p.label,
                    word: p.word,
                    icon: p.icon,
                    replaces: p.replaces ?? "",
                    category: p.category,
                    description: p.description
                }));
    }
}
