import Caelestia.I18n
import qs.modules.nexus.common

RowsPage {
    id: root

    title: Tr.tr("Sidebar")

    SettingRows {
        first: true
        title: Tr.tr("General")
        table: [
            { text: Tr.trCtx("Enabled", "toggle label"), key: "sidebar.enabled" },
            { text: Tr.tr("Show on hover"), about: Tr.tr("Reveal when the cursor reaches the screen edge"), key: "sidebar.showOnHover" },
            { text: Tr.tr("Drag threshold"), about: Tr.tr("Pixels dragged before the sidebar opens"), key: "sidebar.dragThreshold", from: 0, to: 200, step: 5 }
        ]
    }
}
