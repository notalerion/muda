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
            category: "appearance"
        },

        // Connectivity
        // TODO
        // {
        //     label: Tr.tr("Display"),
        //     icon: "monitor",
        //     description: Tr.tr("Output configuration"),
        //     category: "connectivity"
        // },
        {
            label: Tr.tr("Network"),
            icon: "wifi",
            description: Tr.tr("Wi-Fi, ethernet, VPN"),
            category: "connectivity"
        },
        {
            label: Tr.tr("Connected devices"),
            icon: "devices_other",
            description: Tr.tr("Bluetooth, pairing"),
            category: "connectivity",
            noFill: true
        },
        {
            label: Tr.tr("Audio"),
            icon: "volume_up",
            description: Tr.tr("App volumes, sound devices"),
            category: "connectivity"
        },

        // System
        {
            label: Tr.tr("Updates"),
            icon: "update",
            description: Tr.tr("System updates"),
            category: "system"
        },
        {
            label: Tr.tr("Plugins"),
            icon: "extension",
            description: Tr.tr("Manage plugins"),
            category: "system"
        },

        // Shell
        {
            label: Tr.tr("Panels"),
            icon: "dock_to_bottom",
            description: Tr.tr("Dashboard, taskbar, launcher, sidebar"),
            category: "shell"
        },
        {
            label: Tr.tr("Apps"),
            icon: "apps",
            description: Tr.tr("Default apps, favourites, hidden apps"),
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
            description: Tr.tr("Switch, mix parts, save profiles"),
            category: "appearance"
        },

        // Shared desk
        {
            id: "shared-desk",
            label: Tr.tr("Shared desk"),
            icon: "devices",
            description: Tr.tr("Mouse, keyboard, clipboard and files across computers"),
            category: "connectivity"
        },

        // Devices of the computer
        {
            id: "hardware",
            label: Tr.tr("Devices & storage"),
            icon: "hard_drive",
            description: Tr.tr("Drives, printers, mouse, touchpad, storage"),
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
            category: "system"
        },
    ]
}
