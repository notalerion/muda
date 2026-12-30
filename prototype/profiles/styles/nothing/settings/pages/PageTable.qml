// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick

// Settings pages that only this style has (files beside this one); numbers from 1000 on
QtObject {
    id: root

    property var kit: null

    readonly property int homePage: -1
    // replaces: icon of the page of the shell whose place it takes
    readonly property var own: [
        { index: 1002, name: "bluetooth", file: "DevicesPage.qml", label: root.kit?.tr("Bluetooth") ?? "Bluetooth", icon: "bluetooth", replaces: "devices_other", description: "devices headphones mouse keyboard pair" },
        { index: 1003, name: "network", file: "NetworkPage.qml", label: root.kit?.tr("Network") ?? "Network", icon: "wifi", replaces: "wifi", description: "wi-fi wifi cable ethernet vpn airplane address dns" },
        { index: 1006, name: "accounts", file: "AccountsPage.qml", label: root.kit?.tr("Accounts") ?? "Accounts", icon: "person", replaces: "account_circle", description: "user photo picture name email password sign-in automatic administrator add remove" },
        { index: 1024, name: "sound", file: "SoundPage.qml", label: root.kit?.tr("Sound") ?? "Sound", icon: "volume_up", replaces: "volume_up", description: "volume mixer output input microphone balance test app" },
        { index: 1048, name: "controllers", file: "ControllerPage.qml", label: root.kit?.tr("Controllers") ?? "Controllers", icon: "games", description: "game controller gamepad joystick test vibration battery" },
        { index: 1086, name: "special-keys", file: "SpecialKeysPage.qml", label: root.kit?.tr("Special keys") ?? "Special keys", icon: "keyboard", description: "special keys keyboard macro shortcut fn row layout" },
        { index: 1082, name: "hardware", file: "MachinePage.qml", label: root.kit?.tr("Fans") ?? "Fans", icon: "speed", description: "fan quiet performance temperature curve cooling device support add driver laptop" },
        { index: 1081, name: "lights", file: "LightsPage.qml", label: root.kit?.tr("Lights") ?? "Lights", icon: "lightbulb", description: "keyboard light rgb colour effect zone brightness backlight" },
        { index: 1009, name: "accessibility", file: "TextPage.qml", label: root.kit?.tr("Text and pointer") ?? "Text and pointer", icon: "text_size", description: "text size bigger letters fonts of programs mouse pointer cursor" },
        { index: 1020, name: "display", file: "DisplayPage.qml", label: root.kit?.tr("Display") ?? "Display", icon: "monitor", description: "screen resolution refresh rate scale orientation rotate arrange night light brightness" },
        { index: 1023, name: "storage", file: "StoragePage.qml", label: root.kit?.tr("Storage") ?? "Storage", icon: "hard_drive", description: "disk drive partition space temporary files clean recycle bin mount usb" },
        { index: 1100, name: "care", file: "CarePage.qml", label: root.kit?.tr("Care") ?? "Care", icon: "build", replaces: "healing", description: "backup copy restore previous versions repair problem wrong troubleshoot sound network bluetooth printer screen updates slow" },
        { index: 1079, name: "known", file: "KnownPage.qml", label: root.kit?.tr("Places") ?? "Places", icon: "bookmark", description: "known screens places monitor projector tv home school work dock sound device export" },
        { index: 1022, name: "power", file: "PowerPage.qml", label: root.kit?.tr("Power") ?? "Power", icon: "power", replaces: "coffee", description: "screen off lock sleep hibernate battery lid button keep awake" },
        { index: 1054, name: "taskbar", file: "BarPage.qml", label: root.kit?.tr("Bar") ?? "Bar", icon: "dock_to_bottom", description: "taskbar clock seconds transparent floating height" },
        { index: 1051, name: "colors", file: "ColorsPage.qml", label: root.kit?.tr("Colors") ?? "Colors", icon: "palette", description: "accent color colour acento cor red" },
        { index: 1055, name: "fonts", file: "FontsPage.qml", label: root.kit?.tr("Fonts") ?? "Fonts", icon: "font", description: "font install remove preview letters" },
        { index: 1043, name: "startup", file: "StartupPage.qml", label: root.kit?.tr("Startup") ?? "Startup", icon: "play_circle", description: "apps start by themselves autostart sign in" },
        { index: 1090, name: "date-time", file: "TimePage.qml", label: root.kit?.tr("Date & time") ?? "Date & time", icon: "schedule", description: "clock time zone sync calendar seconds" },
        { index: 1056, name: "language", file: "LanguagePage.qml", label: root.kit?.tr("Language & region") ?? "Language & region", icon: "globe", replaces: "globe", description: "language keyboard country format units temperature" },
        { index: 1011, name: "updates", file: "UpdatePage.qml", label: root.kit?.tr("System update") ?? "System update", icon: "update", replaces: "update", description: "update version restore point go back firmware history packages" },
        { index: 1010, name: "privacy", file: "PrivacyPage.qml", label: root.kit?.tr("Privacy") ?? "Privacy", icon: "security", replaces: "shield", description: "recent files camera microphone screen recording permission passwords keyring credentials" },
        { index: 1130, name: "again", file: "AgainPage.qml", label: root.kit?.tr("Open again & sets") ?? "Open again & sets", icon: "history", description: "restore windows after restart session study work game set first start setup questions" },
        { index: 1131, name: "games", file: "GamesPage.qml", label: root.kit?.tr("Games") ?? "Games", icon: "games", description: "library steam epic gog lutris minecraft covers performance quiet" },
        { index: 1132, name: "touch", file: "TouchPage.qml", label: root.kit?.tr("Swipes & hot corners") ?? "Swipes & hot corners", icon: "mouse", description: "gesture three four fingers touchpad corner screen edge" },
        { index: 1096, name: "diagnostics", file: "DiagnosticsPage.qml", label: root.kit?.tr("Diagnostics") ?? "Diagnostics", icon: "speed", description: "errors crash log performance memory processor report bug telemetry" },
        { index: 1095, name: "security", file: "SecurityPage.qml", label: root.kit?.tr("Security") ?? "Security", icon: "lock", replaces: "security", description: "tunnel vpn firewall kill switch private strict mode leak vault" }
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

    function navPages(): var {
        return root.own.map(p => ({
                    origIndex: p.index,
                    label: p.label,
                    icon: p.icon,
                    replaces: p.replaces ?? "",
                    description: p.description
                }));
    }
}
