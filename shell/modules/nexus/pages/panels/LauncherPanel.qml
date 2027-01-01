import Caelestia.Config
import Caelestia.I18n
import qs.modules.nexus.common

RowsPage {
    id: root

    title: Tr.tr("Launcher")

    SettingRows {
        first: true
        title: Tr.tr("General")
        table: [
            { text: Tr.trCtx("Enabled", "toggle label"), key: "launcher.enabled" },
            { text: Tr.tr("Show on hover"), about: Tr.tr("Reveal when the cursor reaches the screen edge"), key: "launcher.showOnHover" }
        ]

        TextFieldRow {
            label: Tr.tr("Action prefix")
            subtext: Tr.tr("Prefix used to run actions in the launcher")
            errorText: Tr.tr("Prefix must not be alphanumeric")
            value: GlobalConfig.launcher.actionPrefix === ">" ? "" : GlobalConfig.launcher.actionPrefix // TODO: replace with empty only when not loaded once loaded state is exposed
            placeholderText: ">"
            maximumLength: 1
            smallField: true
            validate: /^[^a-zA-Z0-9\s]$/
            onEditingFinished: value => {
                if (!field.valid)
                    return;
                /// TODO: replace with GlobalConfig.launcher.resetOption("actionPrefix") on empty commit when reset is fixed
                GlobalConfig.launcher.actionPrefix = value || ">";
                if (GlobalConfig.launcher.actionPrefix === ">")
                    clear();
            }
        }
    }

    SettingRows {
        title: Tr.tr("Display")
        table: [
            { text: Tr.tr("Max items shown"), key: "launcher.maxShown", from: 1, to: 20 },
            { text: Tr.tr("Max wallpapers"), key: "launcher.maxWallpapers", from: 1, to: 30 },
            { text: Tr.tr("Drag threshold"), about: Tr.tr("Pixels dragged before the launcher opens"), key: "launcher.dragThreshold", from: 0, to: 200, step: 5 }
        ]
    }

    SettingRows {
        title: Tr.tr("Behaviour")
        everywhere: true
        table: [
            { text: Tr.tr("Vim keybinds"), about: Tr.tr("Navigate results with Ctrl+hjkl"), key: "launcher.vimKeybinds" },
            { text: Tr.tr("Enable dangerous actions"), about: Tr.tr("Allow actions that shut down or log out"), key: "launcher.enableDangerousActions" }
        ]
    }
}
