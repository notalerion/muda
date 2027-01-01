// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import qs.pieces

StylePages {
    id: root

    // No page of the shell is shown as it is
    readonly property bool whole: true

    homePage: 1000
    folder: Qt.resolvedUrl(".").toString().replace(/\/$/, "")
    means: ({ appearance: "personalization", wallpaper: "background", panels: "taskbar", plugins: "apps", styles: "themes" })
    instead: ({ appearance: "background", hardware: "bluetooth" })
    list: [
        { index: 1000, name: "home", file: "HomePage.qml", label: root.tr("Home"), nav: true },
        { index: 1001, name: "system", file: "SystemPage.qml", label: root.tr("System"), nav: true, leads: true, words: "display sound notifications focus power battery storage multitasking snap clipboard shared desk services about" },
        { index: 1002, name: "bluetooth", file: "DevicesPage.qml", label: root.tr("Bluetooth & devices"), nav: true },
        { index: 1003, name: "network", label: root.tr("Network & internet"), nav: true },
        { index: 1004, name: "personalization", file: "PersonalizationPage.qml", label: root.tr("Personalization"), nav: true },
        { index: 1005, name: "apps", file: "AppsPage.qml", nav: true, leads: true },
        { index: 1006, name: "accounts", nav: true },
        { index: 1007, name: "time", file: "TimePage.qml", label: root.tr("Time & language"), nav: true },
        { index: 1008, name: "gaming", file: "GamingPage.qml", label: root.tr("Gaming"), nav: true },
        { index: 1009, name: "accessibility", label: root.tr("Accessibility"), nav: true },
        { index: 1010, name: "privacy", file: "PrivacyPage.qml", label: root.tr("Privacy & security"), nav: true },
        { index: 1011, name: "updates", label: root.tr("Windows Update"), nav: true },
        { index: 1020, name: "display", parent: 1001 },
        { index: 1021, name: "focus", file: "FocusPage.qml", label: root.tr("Focus"), parent: 1001, words: "concentration concentracion concentracao" },
        { index: 1022, name: "power", label: root.tr("Power & battery"), parent: 1001 },
        { index: 1023, name: "storage", parent: 1001 },
        { index: 1024, name: "sound", label: root.tr("Sound"), parent: 1001 },
        { index: 1025, name: "about", file: "AboutPage.qml", parent: 1001 },
        { index: 1026, name: "notifications", parent: 1001 },
        { index: 1027, name: "services", file: "ServicesPage.qml", parent: 1001 },
        { index: 1033, name: "known-networks", parent: 1003 },
        { index: 1035, name: "add-device", label: root.tr("Bluetooth devices"), parent: 1002 },
        { index: 1036, name: "hotspot", parent: 1003 },
        { index: 1059, name: "multitasking", file: "MultitaskingPage.qml", label: root.tr("Multitasking"), parent: 1001, words: "snap windows alt tab desktops multitarea acoplar ventanas escritorios multitarefa janelas" },
        { index: 1060, name: "clipboard", file: "ClipboardPage.qml", label: root.tr("Clipboard"), parent: 1001, words: "copy paste history portapapeles copiar pegar historial area de transferencia colar" },
        { index: 1040, name: "installed-apps", file: "AppsInstalledPage.qml", label: root.tr("Installed apps"), parent: 1005 },
        { index: 1041, name: "app-details", label: root.tr("App details"), parent: 1040, chosen: true },
        { index: 1042, name: "default-apps", file: "DefaultAppsPage.qml", label: root.tr("Default apps"), parent: 1005 },
        { index: 1043, name: "startup", label: root.tr("Startup"), parent: 1005 },
        { index: 1044, name: "volume-mixer", label: root.tr("Volume mixer"), parent: 1024 },
        { index: 1047, name: "sound-device", parent: 1024 },
        { index: 1048, name: "controllers", parent: 1008 },
        { index: 1133, name: "terminal", parent: 1005 },
        { index: 1045, name: "app-defaults", file: "AppDefaultsPage.qml", label: root.tr("App defaults"), parent: 1042, chosen: true },
        { index: 1046, name: "app-role", file: "AppRolePage.qml", label: root.tr("Default app"), parent: 1042, chosen: true },
        { index: 1050, name: "background", file: "BackgroundPage.qml", label: root.tr("Background"), parent: 1004 },
        { index: 1051, name: "colors", file: "ColorsPage.qml", label: root.tr("Colors"), parent: 1004 },
        { index: 1052, name: "themes", file: "ThemesPage.qml", label: root.tr("Themes"), parent: 1004 },
        { index: 1053, name: "lock-screen", file: "LockScreenPage.qml", label: root.tr("Lock screen"), parent: 1004 },
        { index: 1054, name: "taskbar", file: "TaskbarPage.qml", parent: 1004 },
        { index: 1055, name: "fonts", parent: 1004 },
        { index: 1056, name: "language", parent: 1007 },
        { index: 1057, name: "shared-desk", parent: 1001 },
        { index: 1070, name: "printers", label: root.tr("Printers & scanners"), parent: 1002 },
        { index: 1083, name: "camera", label: root.tr("Cameras"), parent: 1002 },
        { index: 1071, name: "mouse", label: root.tr("Mouse"), parent: 1002 },
        { index: 1072, name: "touchpad", label: root.tr("Touchpad"), parent: 1002 },
        { index: 1073, name: "typing", label: root.tr("Typing"), parent: 1002 },
        { index: 1086, name: "special-keys", parent: 1073 },
        { index: 1137, name: "program-keys", parent: 1009 },
        { index: 1074, name: "pen", label: root.tr("Pen & touch screen"), parent: 1002 },
        { index: 1075, name: "autoplay", file: "AutoPlayPage.qml", label: root.tr("AutoPlay"), parent: 1002, words: "usb drive reproduccion automatica" },
        { index: 1076, name: "device-manager", label: root.tr("Device Manager"), parent: 1002 },
        { index: 1077, name: "computer-management", file: "ComputerPage.qml", label: root.tr("Computer Management"), parent: 1001, words: "disk services devices administracion de equipos discos servicios gestao do computador servicos" },
        { index: 1079, name: "known", parent: 1001 },
        { index: 1082, name: "hardware", shared: "hardware/MachinePage.qml", label: root.tr("Fans and device support"), parent: 1002 },
        { index: 1081, name: "lights", label: root.tr("Dynamic Lighting"), parent: 1004 },
        { index: 1090, name: "date-time", parent: 1007 },
        { index: 1091, name: "font", parent: 1055, chosen: true },
        { index: 1092, name: "activity", label: root.tr("Activity history"), parent: 1010 },
        { index: 1093, name: "app-access", parent: 1010, titled: true },
        { index: 1094, name: "credentials", label: root.tr("Credential Manager"), parent: 1010 },
        { index: 1096, name: "diagnostics", label: root.tr("Diagnostics & feedback"), parent: 1010 },
        { index: 1097, name: "internet", parent: 1010 },
        { index: 1095, name: "security", label: root.tr("Windows Security"), parent: 1010 },
        { index: 1110, name: "update-history", parent: 1011 },
        { index: 1112, name: "recovery", label: root.tr("Recovery"), parent: 1001 },
        { index: 1130, name: "again", parent: 1001 },
        { index: 1131, name: "games", parent: 1008 },
        { index: 1135, name: "captures", label: root.tr("Captures"), parent: 1008 },
        { index: 1132, name: "touch", parent: 1002 },
        { index: 1120, name: "near", label: root.tr("Mobile devices & sharing"), parent: 1002 },
        { index: 1100, name: "repair", file: "TroubleshootPage.qml", label: root.tr("Troubleshoot"), parent: 1001 },
        { index: 1101, name: "troubleshooter", shared: "care/RepairPage.qml", label: root.tr("Troubleshooter"), parent: 1100, chosen: true, titled: true },
        { index: 1103, name: "backup", parent: 1006 },
        { index: 1105, name: "restore", parent: 1103 },
        { index: 1106, name: "versions", parent: 1103, chosen: true },
        { index: 1134, name: "largest", parent: 1023 },
        { index: 1136, name: "same-files", parent: 1023 }
    ]

    // -1: a page of the navigation itself
    function parentOf(idx: int): int {
        return root.page(idx)?.parent ?? -1;
    }

    function navOwner(idx: int): int {
        const up = root.parentOf(idx);
        return up < 0 ? idx : root.navOwner(up);
    }

    function pageBreadcrumb(idx: int): string {
        const up = root.parentOf(idx);
        return up < 0 ? "" : root.page(up).label;
    }

    function findPages(typed: string): var {
        const alone = root.own.filter(p => !p.chosen);
        return Find.findBest(alone, typed, p => p.label, p => `${p.label} ${p.words}`).map(p => {
            const icon = root.page(root.navOwner(p.index)).name;
            return { origIndex: p.index, label: p.label, icon: icon === "updates" ? "update" : icon };
        });
    }

    function navPages(raw: var): var {
        return root.own.filter(p => p.nav).map(p => ({
                    origIndex: p.index,
                    label: p.label,
                    icon: p.name === "updates" ? "update" : p.name
                }));
    }
}
