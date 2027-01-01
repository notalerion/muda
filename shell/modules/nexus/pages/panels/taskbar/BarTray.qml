import Caelestia.I18n
import qs.modules.nexus
import qs.modules.nexus.common

RowsPage {
    id: root

    title: Tr.tr("Tray")

    SettingRows {
        first: true
        table: [
            { text: Tr.tr("Clipboard history"), about: Tr.tr("Show the clipboard button in the bar"), get: () => SettingsKit.services?.taskbar.get("clipboard"), set: on => SettingsKit.services.taskbar.set("clipboard", on) },
            { text: Tr.trCtx("Background", "taskbar tray: draw a background behind the tray"), key: "bar.tray.background" },
            // TRANSLATORS: tint system tray icons with the theme accent colour
            { text: Tr.tr("Recolour icons"), key: "bar.tray.recolour" },
            { text: Tr.trCtx("Compact", "taskbar tray layout"), key: "bar.tray.compact" },
            { text: Tr.tr("Popout on hover"), about: Tr.tr("Show the tray menu popout when hovering"), key: "bar.popouts.tray" }
        ]
    }
}
