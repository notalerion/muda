import Caelestia.I18n
import qs.modules.nexus.common

RowsPage {
    id: root

    title: Tr.tr("OSD")

    SettingRows {
        first: true
        title: Tr.tr("General")
        table: [
            { text: Tr.trCtx("Enabled", "toggle label"), about: Tr.tr("Show the on-screen display panel"), key: "osd.enabled" },
            { text: Tr.tr("Show on hover"), about: Tr.tr("Reveal when the cursor reaches the screen edge"), key: "osd.showOnHover" },
            { text: Tr.tr("Hide delay"), about: Tr.tr("Time before the OSD closes (ms)"), key: "osd.hideDelay", from: 500, to: 5000, step: 100 }
        ]
    }

    SettingRows {
        title: Tr.tr("Sliders")
        table: [
            { text: Tr.tr("Brightness"), about: Tr.tr("Show the screen brightness slider"), key: "osd.enableBrightness" },
            { text: Tr.tr("Microphone"), about: Tr.tr("Show the microphone input slider"), key: "osd.enableMicrophone" }
        ]
    }
}
