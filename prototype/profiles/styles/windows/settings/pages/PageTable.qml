// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick

// Which pages the Windows Settings app has, where each one belongs and what it is called.
// From 1000 on they are pages of this style (files beside this one), below that pages of the shell.
QtObject {
    id: root

    property var kit: null

    readonly property int homePage: 1000
    // No page of the shell is shown as it is
    readonly property bool whole: true

    // shared: a page written once for all styles, in shell/modules/nexus/pages
    readonly property var own: [
        { index: 1000, name: "home", file: "HomePage.qml", label: tr("Home"), nav: true, words: "" },
        { index: 1001, name: "system", file: "SystemPage.qml", label: tr("System"), nav: true, words: "display sound notifications focus power battery storage multitasking snap clipboard shared desk services about" },
        { index: 1002, name: "bluetooth", file: "DevicesPage.qml", label: tr("Bluetooth & devices"), nav: true, words: "mouse headphones pair" },
        { index: 1003, name: "network", file: "NetworkPage.qml", label: tr("Network & internet"), nav: true, words: "wi-fi wifi ethernet vpn hotspot" },
        { index: 1004, name: "personalization", file: "PersonalizationPage.qml", label: tr("Personalization"), nav: true, words: "background wallpaper colors accent colour acento cor dark light themes styles" },
        { index: 1005, name: "apps", file: "AppsPage.qml", label: tr("Apps"), nav: true, words: "default installed" },
        { index: 1006, name: "accounts", file: "AccountsPage.qml", label: tr("Accounts"), nav: true, words: "user picture name password sign-in" },
        { index: 1007, name: "time", file: "TimePage.qml", label: tr("Time & language"), nav: true, words: "date region keyboard typing weather units" },
        { index: 1008, name: "gaming", file: "GamingPage.qml", label: tr("Gaming"), nav: true, words: "game mode controller" },
        { index: 1009, name: "accessibility", file: "AccessibilityPage.qml", label: tr("Accessibility"), nav: true, words: "text size animation transparency visual effects" },
        { index: 1010, name: "privacy", file: "PrivacyPage.qml", label: tr("Privacy & security"), nav: true, words: "lock screen" },
        { index: 1011, name: "updates", file: "UpdatePage.qml", label: tr("Windows Update"), nav: true, words: "" },
        { index: 1020, name: "display", file: "DisplayPage.qml", label: tr("Display"), parent: 1001 },
        { index: 1021, name: "focus", file: "FocusPage.qml", label: tr("Focus"), parent: 1001 },
        { index: 1022, name: "power", file: "PowerPage.qml", label: tr("Power & battery"), parent: 1001 },
        { index: 1023, name: "storage", file: "StoragePage.qml", label: tr("Storage"), parent: 1001 },
        { index: 1024, name: "sound", file: "SoundPage.qml", label: tr("Sound"), parent: 1001 },
        { index: 1025, name: "about", file: "AboutPage.qml", label: tr("About"), parent: 1001 },
        { index: 1026, name: "notifications", file: "NotificationsPage.qml", label: tr("Notifications"), parent: 1001 },
        { index: 1027, name: "services", file: "ServicesPage.qml", label: tr("Services"), parent: 1001 },
        { index: 1030, name: "wifi", file: "NetworkWifiPage.qml", label: tr("Wi-Fi"), parent: 1003 },
        { index: 1031, name: "ethernet", file: "NetworkCardPage.qml", label: tr("Ethernet"), parent: 1003 },
        { index: 1032, name: "wifi-properties", file: "NetworkWifiCardPage.qml", label: tr("Wi-Fi properties"), parent: 1003 },
        { index: 1033, name: "known-networks", file: "NetworkKnownPage.qml", label: tr("Manage known networks"), parent: 1003 },
        { index: 1034, name: "vpn", file: "NetworkVpnPage.qml", label: tr("VPN"), parent: 1003 },
        { index: 1035, name: "add-device", file: "BluetoothAddPage.qml", label: tr("Add a device"), parent: 1002 },
        { index: 1036, name: "hotspot", file: "HotspotPage.qml", label: tr("Mobile hotspot"), parent: 1003 },
        { index: 1037, name: "dial-up", file: "NetworkDialPage.qml", label: tr("Mobile & dial-up"), parent: 1003, words: "pppoe apn sim modem phone usb" },
        { index: 1059, name: "multitasking", file: "MultitaskingPage.qml", label: tr("Multitasking"), parent: 1001 },
        { index: 1060, name: "clipboard", file: "ClipboardPage.qml", label: tr("Clipboard"), parent: 1001 },
        { index: 1040, name: "installed-apps", file: "AppsInstalledPage.qml", label: tr("Installed apps"), parent: 1005 },
        { index: 1041, name: "app-details", file: "AppDetailsPage.qml", label: tr("App details"), parent: 1040 },
        { index: 1042, name: "default-apps", file: "DefaultAppsPage.qml", label: tr("Default apps"), parent: 1005 },
        { index: 1043, name: "startup", shared: "apps/StartupApps.qml", label: tr("Startup"), parent: 1005 },
        { index: 1044, name: "volume-mixer", file: "MixerPage.qml", label: tr("Volume mixer"), parent: 1024 },
        { index: 1047, name: "sound-device", file: "SoundDevicePage.qml", label: tr("Properties"), parent: 1024 },
        { index: 1048, name: "controllers", file: "ControllerPage.qml", label: tr("Game controllers"), parent: 1008, words: "gamepad joystick controller test vibration battery" },
        { index: 1133, name: "terminal", file: "TerminalPage.qml", label: tr("Terminal"), parent: 1005, words: "kitty powershell font size opacity transparency cursor console" },
        { index: 1045, name: "app-defaults", file: "AppDefaultsPage.qml", label: tr("App defaults"), parent: 1042 },
        { index: 1046, name: "app-role", file: "AppRolePage.qml", label: tr("Default app"), parent: 1042 },
        { index: 1050, name: "background", file: "BackgroundPage.qml", label: tr("Background"), parent: 1004 },
        { index: 1051, name: "colors", file: "ColorsPage.qml", label: tr("Colors"), parent: 1004, words: "accent color colour acento cor taskbar title bar dark light transparency" },
        { index: 1052, name: "themes", file: "ThemesPage.qml", label: tr("Themes"), parent: 1004 },
        { index: 1053, name: "lock-screen", file: "LockScreenPage.qml", label: tr("Lock screen"), parent: 1004 },
        { index: 1054, name: "taskbar", file: "TaskbarPage.qml", label: tr("Taskbar"), parent: 1004 },
        { index: 1055, name: "fonts", file: "FontsPage.qml", label: tr("Fonts"), parent: 1004 },
        { index: 1056, name: "language", file: "LanguagePage.qml", label: tr("Language & region"), parent: 1007 },
        { index: 1057, name: "shared-desk", file: "SharedDeskPage.qml", label: tr("Shared desk"), parent: 1001, words: "twindesk mouse keyboard two computers share kvm" },
        { index: 1058, name: "sign-in-options", file: "SignInPage.qml", label: tr("Sign-in options"), parent: 1006, words: "password lock automatic fingerprint" },
        { index: 1065, name: "your-info", file: "YourInfoPage.qml", label: tr("Your info"), parent: 1006, words: "photo picture camera name email" },
        { index: 1066, name: "other-users", file: "OtherUsersPage.qml", label: tr("Other users"), parent: 1006, words: "add account family administrator remove" },
        { index: 1070, name: "printers", file: "PrintersPage.qml", label: tr("Printers & scanners"), parent: 1002, words: "printer scanner queue test page" },
        { index: 1071, name: "mouse", file: "MousePage.qml", label: tr("Mouse"), parent: 1002, words: "pointer speed double click button scroll" },
        { index: 1072, name: "touchpad", file: "TouchpadPage.qml", label: tr("Touchpad"), parent: 1002, words: "gestures tap scroll" },
        { index: 1073, name: "typing", file: "TypingPage.qml", label: tr("Typing"), parent: 1002, words: "keyboard repeat num lock" },
        { index: 1086, name: "special-keys", file: "SpecialKeysPage.qml", label: tr("Special keys"), parent: 1073, words: "keyboard macro remap shortcut fn row copilot key layout" },
        { index: 1074, name: "pen", file: "PenPage.qml", label: tr("Pen"), parent: 1002, words: "tablet" },
        { index: 1075, name: "autoplay", file: "AutoPlayPage.qml", label: tr("AutoPlay"), parent: 1002, words: "usb drive" },
        { index: 1076, name: "device-manager", file: "DeviceManagerPage.qml", label: tr("Device Manager"), parent: 1002, words: "driver hardware" },
        { index: 1077, name: "computer-management", file: "ComputerPage.qml", label: tr("Computer Management"), parent: 1001, words: "" },
        { index: 1079, name: "known", file: "KnownPage.qml", label: tr("Known screens and places"), parent: 1001, words: "monitor projector tv home school work dock place sound device export" },
        { index: 1082, name: "hardware", file: "MachinePage.qml", label: tr("Fans and device support"), parent: 1002, words: "fan quiet performance temperature curve cooling driver laptop add" },
        { index: 1081, name: "lights", file: "LightsPage.qml", label: tr("Dynamic Lighting"), parent: 1004, words: "keyboard light rgb colour effect zone brightness backlight" },
        { index: 1090, name: "date-time", file: "DateTimePage.qml", label: tr("Date & time"), parent: 1007, words: "clock time zone sync ntp calendar seconds" },
        { index: 1091, name: "font", file: "FontPage.qml", label: tr("Font"), parent: 1055, words: "" },
        { index: 1092, name: "activity", file: "ActivityPage.qml", label: tr("Activity history"), parent: 1010, words: "recent files opened clear" },
        { index: 1093, name: "app-access", file: "AppAccessPage.qml", label: tr("App permissions"), parent: 1010, words: "camera microphone screen recording permission" },
        { index: 1094, name: "credentials", file: "CredentialsPage.qml", label: tr("Credential Manager"), parent: 1010, words: "passwords keyring wallet secrets" },
        { index: 1096, name: "diagnostics", file: "DiagnosticsPage.qml", label: tr("Diagnostics & feedback"), parent: 1010, words: "errors crash log performance memory report bug telemetry" },
        { index: 1095, name: "security", file: "SecurityPage.qml", label: tr("Windows Security"), parent: 1010, words: "firewall vpn tunnel kill switch protection private strict leak vault" },
        { index: 1110, name: "update-history", file: "UpdateHistoryPage.qml", label: tr("Update history"), parent: 1011, words: "installed packages versions" },
        { index: 1111, name: "update-advanced", file: "UpdateAdvancedPage.qml", label: tr("Advanced options"), parent: 1011, words: "update active hours optional firmware aur flatpak pacnew" },
        { index: 1112, name: "recovery", file: "RecoveryPage.qml", label: tr("Recovery"), parent: 1001, words: "restore point snapshot go back uninstall update rollback" },
        { index: 1130, name: "again", file: "AgainPage.qml", label: tr("Open again & sets"), parent: 1001, words: "restore windows after restart session study work game set first start setup questions" },
        { index: 1131, name: "games", file: "GamesPage.qml", label: tr("Games"), parent: 1008, words: "library steam epic gog lutris minecraft covers performance quiet" },
        { index: 1132, name: "touch", file: "TouchPage.qml", label: tr("Swipes & hot corners"), parent: 1002, words: "gesture three four fingers touchpad corner screen edge" },
        { index: 1120, name: "near", file: "NearPage.qml", label: tr("Mobile devices & sharing"), parent: 1002, words: "phone link nearby sharing kde connect localsend android iphone send files" },
        { index: 1100, name: "repair", file: "TroubleshootPage.qml", label: tr("Troubleshoot"), parent: 1001, words: "problem wrong broken fix repair help" },
        { index: 1101, name: "troubleshooter", file: "TroubleshooterPage.qml", label: tr("Troubleshooter"), parent: 1100, words: "" },
        { index: 1102, name: "storage-sense", file: "StorageSensePage.qml", label: tr("Storage Sense"), parent: 1023, words: "clean automatically bin downloads" },
        { index: 1103, name: "backup", file: "BackupPage.qml", label: tr("Backup"), parent: 1006, words: "file history copy restore disk nas server" },
        { index: 1104, name: "backup-place", file: "BackupPlacePage.qml", label: tr("Add a place"), parent: 1103, words: "" },
        { index: 1105, name: "restore", file: "BackupFilesPage.qml", label: tr("Restore files"), parent: 1103, words: "deleted lost" },
        { index: 1106, name: "versions", file: "VersionsPage.qml", label: tr("Previous versions"), parent: 1103, words: "" },
        { index: 1078, name: "temporary", file: "TemporaryPage.qml", label: tr("Temporary files"), parent: 1023, words: "clean cache" }
    ]

    // Pages of the shell: [parent, title]
    readonly property var shared: [
        [1004, tr("Background")],
        [1003, tr("Connections")],
        [1002, tr("Devices")],
        [1001, tr("Sound")],
        [1011, tr("Windows Update")],
        [1005, tr("Plugins")],
        [1004, tr("Taskbar & panels")],
        [1005, tr("Default apps")],
        [1001, tr("Services")],
        [1007, tr("Language & region")],
        [1001, tr("About")],
        [1004, tr("Themes")],
        [1001, tr("Shared desk")],
        [1002, tr("Devices")]
    ]

    // The page of this style for a page of the shell.
    readonly property var replaced: ({ 0: 1050, 1: 1003, 2: 1002, 3: 1024, 4: 1011, 5: 1005, 6: 1054, 7: 1042, 8: 1027, 9: 1056, 10: 1025, 11: 1052, 12: 1057, 13: 1002 })

    function replacement(idx: int): int {
        return root.replaced[idx] ?? -1;
    }

    function tr(text: string): string {
        return root.kit ? root.kit.tr(text) : text;
    }

    function page(idx: int): var {
        return root.own.find(p => p.index === idx) ?? null;
    }

    function pageUrl(idx: int): string {
        const p = root.page(idx);
        return p ? Qt.resolvedUrl(p.file).toString() : "";
    }

    function pageIndex(name: string): int {
        const p = root.own.find(p => p.name === name);
        if (p)
            return p.index;
        return ({ battery: 1022, appearance: 1004, devices: 1002, language: 9, region: 9, audio: 1024 })[name] ?? -1;
    }

    // -1: a page of the navigation itself
    function parentOf(idx: int): int {
        return idx >= 1000 ? (root.page(idx)?.parent ?? -1) : (root.shared[idx]?.[0] ?? -1);
    }

    function navOwner(idx: int): int {
        const up = root.parentOf(idx);
        return up < 0 ? idx : root.navOwner(up);
    }

    function pageBreadcrumb(idx: int): string {
        const up = root.parentOf(idx);
        return up < 0 ? "" : root.page(up).label;
    }

    function pageTitle(idx: int, rawTitle: string): string {
        return (idx >= 1000 ? root.page(idx)?.label : root.shared[idx]?.[1]) ?? rawTitle;
    }

    // Every word must fit. Left out: pages about one thing that is chosen on the page before
    function findPages(words: var): var {
        return root.own.filter(p => {
            const text = `${p.label} ${p.words ?? ""}`.toLowerCase();
            return ![1032, 1041, 1045, 1046, 1047, 1091, 1101, 1106].includes(p.index) && words.every(w => text.includes(w));
        }).map(p => {
            const icon = root.page(root.navOwner(p.index)).name;
            return { origIndex: p.index, label: p.label, icon: icon === "updates" ? "update" : icon };
        });
    }

    function navPages(raw: var): var {
        return root.own.filter(p => p.nav).map(p => ({
                    origIndex: p.index,
                    label: p.label,
                    icon: p.name === "updates" ? "update" : p.name,
                    description: p.words
                }));
    }
}
