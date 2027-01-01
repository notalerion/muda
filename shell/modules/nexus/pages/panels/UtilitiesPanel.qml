pragma ComponentBehavior: Bound

import Caelestia.Config
import Caelestia.I18n
import qs.modules.nexus
import qs.modules.nexus.common

RowsPage {
    id: root

    function isToggleOn(id: string): bool {
        const item = Config.utilities.quickToggles.values.find(t => t.id === id);
        return item?.enabled ?? false;
    }

    function setToggleOn(id: string, on: bool): void {
        const list = GlobalConfig.utilities.quickToggles;
        for (let i = 0; i < list.count; i++) {
            const item = list.at(i);
            if (item.id === id) {
                item.enabled = on;
                return;
            }
        }
        list.insert({
            id,
            enabled: on
        });
    }

    function quickToggle(id: string, text: string, about: string): var {
        return { text, about, get: () => root.isToggleOn(id), set: on => root.setToggleOn(id, on) };
    }

    title: Tr.tr("Utilities")

    SettingRows {
        first: true
        title: Tr.tr("General")
        table: [
            { text: Tr.trCtx("Enabled", "toggle label"), about: Tr.tr("Show the utilities panel"), key: "utilities.enabled" },
            { text: Tr.tr("Show on hover"), about: Tr.tr("Reveal when the cursor reaches the screen edge"), key: "utilities.showOnHover" }
        ]
    }

    SettingRows {
        title: Tr.tr("Cards")
        table: [
            { text: Tr.tr("Keep awake"), about: Tr.tr("Show the idle inhibitor card"), key: "utilities.cards.keepAwake" },
            { text: Tr.tr("Screen recorder"), about: Tr.tr("Show the screen recorder card"), key: "utilities.cards.recorder" },
            { text: Tr.tr("Quick toggles"), about: Tr.tr("Show the quick toggles card"), key: "utilities.cards.quickToggles" }
        ]
    }

    SettingRows {
        title: Tr.tr("Quick toggles")
        disabled: !Config.utilities.cards.quickToggles
        table: [
            root.quickToggle("wifi", Tr.tr("Wi-Fi"), Tr.tr("Toggle wireless networking")),
            root.quickToggle("bluetooth", Tr.tr("Bluetooth"), Tr.tr("Toggle the Bluetooth adapter")),
            root.quickToggle("mic", Tr.tr("Microphone"), Tr.tr("Mute or unmute the default source")),
            root.quickToggle("settings", Tr.tr("Settings"), Tr.tr("Open the settings window")),
            root.quickToggle("gameMode", Tr.tr("Game mode"), Tr.tr("Toggle game mode")),
            root.quickToggle("wallpaperPlaying", Tr.tr("Live wallpaper"), Tr.tr("Play or pause the live wallpaper")),
            root.quickToggle("dnd", Tr.tr("Do not disturb"), Tr.tr("Silence notifications")),
            ...(SettingsKit.services?.inputs?.touchThere ? [root.quickToggle("touchScreen", Tr.tr("Touch screen"), Tr.tr("Switch the touch screen off and on"))] : []),
            root.quickToggle("vpn", Tr.tr("VPN"), Tr.tr("Connect or disconnect the VPN"))
        ]
    }
}
