import Caelestia.Config
import Caelestia.I18n
import qs.modules.nexus.common

RowsPage {
    id: root

    function hasFigures(): bool {
        return root.Config.paths.mediaGif !== "" || root.Config.paths.sessionGif !== "";
    }

    function setFigures(on: bool): void {
        GlobalConfig.paths.mediaGif = on ? "root:/assets/bongocat.gif" : "";
        GlobalConfig.paths.sessionGif = on ? "root:/assets/kurukuru.gif" : "";
    }

    title: Tr.tr("Dashboard")

    SettingRows {
        first: true
        title: Tr.tr("General")
        table: [
            { text: Tr.trCtx("Enabled", "toggle label"), key: "dashboard.enabled" },
            { text: Tr.tr("Show on hover"), about: Tr.tr("Reveal when the cursor reaches the screen edge"), key: "dashboard.showOnHover" },
            { text: Tr.tr("Show clock seconds"), about: Tr.tr("Display seconds for the clock in the main panel"), key: "dashboard.showClockSeconds" },
            { text: Tr.tr("Animated characters"), about: Tr.tr("A cat that plays along with the music, and a figure beside the power buttons"), get: root.hasFigures, set: root.setFigures }
        ]
    }

    SettingRows {
        title: Tr.tr("Tabs")
        table: [
            { text: Tr.tr("Dashboard"), key: "dashboard.showDashboard" },
            { text: Tr.tr("Media"), key: "dashboard.showMedia" },
            { text: Tr.tr("Performance"), key: "dashboard.showPerformance" },
            { text: Tr.tr("Weather"), key: "dashboard.showWeather" }
        ]
    }

    SettingRows {
        title: Tr.tr("Performance widgets")
        table: [
            { text: Tr.tr("Battery"), key: "dashboard.performance.showBattery" },
            { text: Tr.tr("GPU"), key: "dashboard.performance.showGpu" },
            { text: Tr.tr("CPU"), key: "dashboard.performance.showCpu" },
            { text: Tr.tr("Memory"), key: "dashboard.performance.showMemory" },
            { text: Tr.tr("Storage"), key: "dashboard.performance.showStorage" },
            { text: Tr.tr("Network"), key: "dashboard.performance.showNetwork" }
        ]
    }

    SettingRows {
        title: Tr.tr("Behaviour")
        table: [
            { text: Tr.tr("Drag threshold"), about: Tr.tr("Pixels dragged before the dashboard opens"), key: "dashboard.dragThreshold", from: 0, to: 200, step: 5 }
        ]
    }
}
