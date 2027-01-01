import QtQuick
import Quickshell
import Caelestia.Config
import Caelestia.I18n
import Caelestia.Services
import qs.components
import qs.components.controls
import qs.services
import qs.modules.nexus
import qs.modules.nexus.common

RowsPage {
    id: root

    title: Tr.tr("Services")

    // Detected running players, used as default-player options
    Variants {
        id: playerVariants

        model: [...new Set(Players.list.map(p => Players.getIdentity(p)).filter(id => id))]

        MenuItem {
            required property string modelData

            text: modelData
            icon: modelData === GlobalConfig.services.defaultPlayer ? "check" : ""
            activeIcon: "music_note"
        }
    }

    SettingRows {
        first: true
        nState: root.nState
        table: [
            { text: Tr.tr("Services and open ports"), about: Tr.tr("What runs on this computer, and who can reach it"), icon: "settings_ethernet", run: () => SettingsKit.services?.session?.execApp("services"), end: "open_in_new" },
            { text: Tr.tr("Known screens and places"), about: Tr.tr("What is set again by itself with each display, place and device"), icon: "home_work", page: "services/KnownPage.qml" }
        ]
    }

    SettingRows {
        title: Tr.tr("Notifications")
        nState: root.nState
        table: [
            { text: Tr.tr("Notifications"), about: Tr.tr("Notifications, toasts, timeouts"), icon: "notifications", page: "services/NotificationsPage.qml" }
        ]
    }

    SettingRows {
        title: Tr.tr("Polling")
        everywhere: true
        table: [
            // TRANSLATORS: ms is the millisecond unit, leave it untranslated
            { key: "dashboard.mediaUpdateInterval", text: Tr.tr("Media refresh"), about: Tr.tr("How often the media position updates (ms)"), from: 100, to: 2000, step: 50 },
            // TRANSLATORS: CPU and GPU are hardware abbreviations, leave them untranslated
            { key: "dashboard.resourceUpdateInterval", text: Tr.tr("System stats refresh"), about: Tr.tr("CPU, memory and GPU update interval (seconds)"), from: 0.5, to: 10, step: 0.5, shows: 0.001 },
            { key: "nexus.networkRescanInterval", text: Tr.tr("Wi-Fi rescan"), about: Tr.tr("How often available networks are rescanned (seconds)"), from: 5, to: 120, step: 5, shows: 0.001 }
        ]
    }

    Group {
        title: Tr.tr("Media & lyrics")

        // The values are those of config::LyricsBackend
        RowTable {
            table: [
                {
                    text: Tr.tr("Lyrics backend"), about: Tr.tr("Source used to fetch synced lyrics"),
                    get: () => Lyrics.preferredBackend, set: value => Lyrics.preferredBackend = value,
                    choices: [
                        { text: Tr.trCtx("Auto", "lyrics backend"), value: 0 },
                        { text: Tr.trCtx("Local", "lyrics backend"), value: 1 },
                        { text: "LRCLIB", value: 2 },
                        { text: "NetEase", value: 3 }
                    ]
                }
            ]
        }

        SelectRow {
            label: Tr.tr("Default player")
            subtext: Tr.tr("Preferred media player when several are open")
            menuItems: playerVariants.instances
            active: menuItems.find(i => i.text === GlobalConfig.services.defaultPlayer) ?? null
            fallbackIcon: "music_note"
            fallbackText: GlobalConfig.services.defaultPlayer || Tr.trCtx("Auto", "default media player")
            onSelected: item => GlobalConfig.services.defaultPlayer = item.text
        }
    }

    SettingRows {
        title: Tr.tr("Input increments")
        everywhere: true
        table: [
            { key: "services.audioIncrement", text: Tr.tr("Volume step"), about: Tr.tr("Amount the volume changes per scroll (%)"), from: 1, to: 50, shows: 100 },
            { key: "services.brightnessIncrement", text: Tr.tr("Brightness step"), about: Tr.tr("Amount the brightness changes per scroll (%)"), from: 1, to: 50, shows: 100 }
        ]
    }

    SettingRows {
        title: Tr.tr("Service tuning")
        everywhere: true
        table: [
            { key: "services.visualiserBars", text: Tr.tr("Dots around the cover"), about: Tr.tr("How many make the ring around the picture of the music"), from: 10, to: 120, step: 2 },
            { text: Tr.tr("Smart scheme mode"), about: Tr.tr("Pick light or dark mode based on the wallpaper"), get: () => LibConfig.smartMode, set: on => LibConfig.smartMode = on },
            { text: Tr.tr("Smart scheme flavour"), about: Tr.tr("Derive the dynamic scheme flavour from the wallpaper"), get: () => LibConfig.smartFlavour, set: on => LibConfig.smartFlavour = on },
            // The values are those of config::GpuType
            {
                key: "services.gpuType", text: Tr.tr("GPU"), about: () => Gpu.name ? Tr.tr("Monitoring: %1").arg(Gpu.name) : Tr.tr("Override for GPU type"), above: true,
                choices: [
                    { text: Tr.trCtx("Auto", "gpu type"), value: 0 },
                    { text: "NVIDIA", value: 1 },
                    { text: Tr.trCtx("Generic", "gpu type"), value: 2 },
                    { text: Tr.trCtx("None", "gpu type"), value: 3 }
                ]
            }
        ]
    }
}
