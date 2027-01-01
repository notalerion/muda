import Caelestia.I18n
import qs.modules.nexus.common

RowsPage {
    id: root

    title: Tr.tr("Active window")

    SettingRows {
        first: true
        table: [
            { text: Tr.trCtx("Compact", "taskbar active window layout"), key: "bar.activeWindow.compact" },
            { text: Tr.trCtx("Inverted", "taskbar active window: swap the title and class order"), key: "bar.activeWindow.inverted" },
            { text: Tr.tr("Show on hover"), about: Tr.tr("Only show the active window title while hovering"), key: "bar.activeWindow.showOnHover" },
            { text: Tr.tr("Popout on hover"), about: Tr.tr("Show a window details popout when hovering"), key: "bar.popouts.activeWindow" }
        ]
    }
}
