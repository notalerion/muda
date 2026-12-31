pragma Singleton

import QtQuick
import Caelestia.I18n

QtObject {
    id: root

    readonly property list<var> pages: [
        // Appearance
        {
            label: Tr.tr("Wallpaper & style"),
            icon: "palette",
            description: Tr.tr("Wallpaper, fonts, colours"),
            words: Tr.tr("dark light theme blur transparency background"),
            category: "appearance"
        },

        // Connectivity
        {
            label: Tr.tr("Network"),
            icon: "wifi",
            description: Tr.tr("Wi-Fi, ethernet, VPN"),
            words: Tr.tr("internet ip dns proxy"),
            category: "connectivity"
        },
        {
            label: Tr.tr("Connected devices"),
            icon: "devices_other",
            description: Tr.tr("Bluetooth, pairing"),
            words: Tr.tr("headphones controller"),
            category: "connectivity",
            noFill: true
        },
        {
            label: Tr.tr("Audio"),
            icon: "volume_up",
            description: Tr.tr("App volumes, sound devices"),
            words: Tr.tr("microphone speaker equaliser"),
            category: "connectivity"
        },

        // System
        {
            id: "updates",
            label: Tr.tr("Updates"),
            icon: "update",
            description: Tr.tr("System, programs, firmware, restore points"),
            category: "system"
        },
        {
            label: Tr.tr("Plugins"),
            icon: "extension",
            description: Tr.tr("Manage plugins"),
            underConstruction: true,
            category: "system"
        },

        // Shell
        {
            label: Tr.tr("Panels"),
            icon: "dock_to_bottom",
            description: Tr.tr("Dashboard, taskbar, launcher, sidebar"),
            words: Tr.tr("bar notifications lock screen tray"),
            category: "shell"
        },
        {
            label: Tr.tr("Apps"),
            icon: "apps",
            description: Tr.tr("Default apps, favourites, hidden apps"),
            words: Tr.tr("browser terminal store install remove programs"),
            category: "shell"
        },
        {
            label: Tr.tr("Services"),
            icon: "build",
            description: Tr.tr("Poll intervals, lyrics backend"),
            category: "shell"
        },
        {
            label: Tr.tr("Language & region"),
            icon: "globe",
            description: Tr.tr("UI language, weather location, display units"),
            words: Tr.tr("time date keyboard layout temperature"),
            category: "shell"
        },

        // About
        {
            label: Tr.tr("About"),
            icon: "info",
            description: Tr.tr("System information, credits"),
            category: "about"
        },

        // Styles
        {
            id: "styles",
            label: Tr.tr("Styles"),
            icon: "widgets",
            description: Tr.tr("Themes and setups: widgets, wallpaper, colours"),
            category: "appearance"
        },

        // Shared desk
        {
            id: "shared-desk",
            label: Tr.tr("Shared desk"),
            icon: "devices",
            description: Tr.tr("Mouse, keyboard, clipboard and files across computers"),
            words: "twindesk two computers share kvm",
            category: "connectivity"
        },

        // Devices of the computer
        {
            id: "hardware",
            label: Tr.tr("Devices & storage"),
            icon: "hard_drive",
            description: Tr.tr("Drives, printers, mouse, touchpad, storage"),
            words: `${Tr.tr("keyboard pointer cursor lights fans special keys disks usb")} game controllers gamepads joysticks`,
            category: "system"
        },

        // The user's account and the others
        {
            id: "accounts",
            label: Tr.tr("Accounts"),
            icon: "account_circle",
            description: Tr.tr("Picture, name, password, other users"),
            category: "system"
        },

        // What is kept about the user, and what apps may use
        {
            id: "privacy",
            label: Tr.tr("Privacy"),
            icon: "shield",
            description: Tr.tr("Recent files, camera, microphone, saved passwords"),
            words: Tr.tr("diagnostics errors crash performance report a problem bug feedback idea"),
            category: "system"
        },

        // Staying awake
        {
            id: "power",
            label: Tr.tr("Power"),
            icon: "coffee",
            description: Tr.tr("Energy saver, keep awake: how long, screen, lid, battery"),
            words: Tr.tr("sleep suspend charge limit"),
            category: "system"
        },

        // Modes, tunnels, firewall
        {
            id: "security",
            label: Tr.tr("Security"),
            icon: "security",
            description: Tr.tr("Modes, tunnels, firewall, check of this computer"),
            category: "system"
        },

        // Something is wrong, cleaning, backup
        {
            id: "care",
            label: Tr.tr("Care"),
            icon: "healing",
            description: Tr.tr("Repair what is wrong, clean up, backup"),
            category: "system"
        },

        // Phones and near devices
        {
            id: "near",
            label: Tr.tr("Phone & nearby"),
            icon: "smartphone",
            description: Tr.tr("KDE Connect, notifications, files, send to near devices"),
            category: "connectivity"
        },

        {
            id: "again",
            label: Tr.tr("Open again & sets"),
            icon: "history",
            description: Tr.tr("Windows after signing in, programs by one click"),
            category: "system"
        },

        {
            id: "games",
            label: Tr.tr("Games"),
            icon: "stadia_controller",
            description: Tr.tr("All games, quiet and speed while one runs"),
            category: "system"
        },

        {
            id: "touch",
            label: Tr.tr("Swipes & hot corners"),
            icon: "swipe",
            description: Tr.tr("Three and four fingers, corners of the screen"),
            category: "system"
        },

        {
            id: "display",
            label: Tr.tr("Display"),
            icon: "monitor",
            description: Tr.tr("Places, size, resolution, brightness"),
            category: "system"
        }
    ]
}
