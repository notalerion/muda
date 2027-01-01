import Caelestia.I18n
import qs.modules.nexus.common

RowsPage {
    id: root

    title: Tr.tr("Clock")

    SettingRows {
        first: true
        table: [
            { text: Tr.trCtx("Background", "taskbar clock: draw a background behind the clock"), key: "bar.clock.background" },
            { text: Tr.tr("Show date"), key: "bar.clock.showDate" },
            { text: Tr.tr("Show icon"), key: "bar.clock.showIcon" },
            { text: Tr.tr("Show seconds"), key: "bar.clock.showSeconds" }
        ]
    }
}
