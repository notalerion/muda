// SPDX-License-Identifier: GPL-3.0-or-later
// From: upstream/glyph-rice/config/quickshell/glyph/deck/Deck.qml, the panel and its five parts (GPL-3.0)
pragma ComponentBehavior: Bound

import QtQuick
import qs.pieces
import "../../../styles/nothing/glyph"

Rectangle {
    id: root

    required property var services
    required property var parts
    property bool open: false

    readonly property int bodyHeight: 232
    readonly property var system: root.services.system
    readonly property var weather: root.services.weather
    readonly property var media: root.services.media
    readonly property var now: root.services.clock.date
    readonly property var spoken: Qt.locale(root.services.i18n.locale)
    readonly property bool measures: root.open && (root.parts.includes("perf") || root.parts.includes("net"))

    readonly property bool works: root.open && root.parts.includes("perf")
    readonly property var busiest: root.system.load.top.length > 0 ? root.system.load.top : Array(4).fill({ name: "--", cpu: 0 })
    readonly property var columns: root.paired(root.system.load.cores, 20)
    property var traffic: []

    readonly property var signOf: ({
        clear_day: "\u{F0599}",
        partly_cloudy_day: "\u{F0595}",
        cloud: "\u{F0590}",
        foggy: "\u{F0591}",
        rainy: "\u{F0597}",
        cloudy_snowing: "\u{F0598}",
        snowing_heavy: "\u{F0598}",
        thunderstorm: "\u{F0593}",
        cloud_alert: "\u{F0590}"
    })
    readonly property bool sky: root.weather.icon !== "" && root.weather.icon !== "cloud_alert"

    function tr(text: string): string {
        return root.services.i18n.tr(text);
    }
    function paired(values: var, most: int): var {
        const each = Math.max(1, Math.ceil(values.length / most));
        return Array.from({ length: Math.ceil(values.length / each) }, (_, i) => Math.max(...values.slice(i * each, (i + 1) * each)));
    }

    onMeasuresChanged: {
        root.system.setStatsActive(root.measures);
        root.system.setGraphsActive(root.measures);
    }
    onWorksChanged: root.system.setLoadActive(root.works)
    Component.onDestruction: {
        if (root.works)
            root.system.setLoadActive(false);
        if (root.measures) {
            root.system.setStatsActive(false);
            root.system.setGraphsActive(false);
        }
    }

    Connections {
        target: root.open && root.parts.includes("net") ? root.system : null

        function onTrafficMeasured(): void {
            root.traffic = root.system.traffic(20);
        }
    }
    Played {
        id: played

        media: root.media
        live: root.open && root.parts.includes("media")
        counts: true
    }

    width: row.width + 52
    height: root.bodyHeight + 52
    radius: Theme.corner(40)
    color: Theme.surf("deck")
    border.width: 1
    border.color: Theme.rim("deck")

    Row {
        id: row
        x: 26
        y: 26
        spacing: 16
        Repeater {
            model: root.parts
            Row {
                id: cell
                required property string modelData
                required property int index
                spacing: 16
                Image {
                    visible: cell.index > 0
                    width: 4
                    height: root.bodyHeight
                    fillMode: Image.TileVertically
                    source: visible ? "data:image/svg+xml," + encodeURIComponent(`<svg xmlns="http://www.w3.org/2000/svg" width="4" height="10"><circle cx="2" cy="5" r="1.5" fill="${String(Theme.s3)}"/></svg>`) : ""
                }
                Loader { sourceComponent: ({ clock: clockC, weather: weatherC, perf: perfC, net: netC, media: mediaC })[cell.modelData] }
            }
        }
    }

    Component {
        id: clockC
        Column {
            width: Math.max(216, date.implicitWidth)
            Lb { text: root.spoken.dayName(root.now.getDay()) + (Theme.state.clock24 ? "" : root.now.getHours() < 12 ? " · am" : " · pm") }
            Num {
                topPadding: lead + 10
                text: Theme.hh(root.now) + Qt.formatTime(root.now, ":mm")
                font.pixelSize: 72
            }
            Lb { id: date; topPadding: 12; text: `${root.spoken.toString(root.now, "d MMMM")} · ${root.tr("Week %1").arg(Days.weekOfYear(root.now))}` }
            Item { width: 1; height: 24 }
            Seg { width: parent.width; height: 6; n: 24; f: root.weather.daylight(root.now) || 0 }
            Item {
                width: parent.width
                height: 28
                Meta { y: 12; icon: "\u{F059C}"; text: root.weather.sunrise || "--:--" }
                Meta { y: 12; anchors.right: parent.right; icon: "\u{F059B}"; text: root.weather.sunset || "--:--" }
            }
        }
    }

    Component {
        id: weatherC
        Column {
            width: 188
            Lb { width: parent.width; elide: Text.ElideRight; text: root.weather.description }
            Item { width: 1; height: 10 }
            Row {
                spacing: 8
                Icon {
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.signOf[root.weather.icon] ?? root.signOf.cloud
                    font.pixelSize: 48
                    layer.enabled: true
                    layer.effect: Dm { step: 3 }
                }
                Num { anchors.verticalCenter: parent.verticalCenter; text: root.weather.degrees(root.weather.temp) || "--"; font.pixelSize: 54 }
            }
            Lb { topPadding: 8; width: parent.width; elide: Text.ElideRight; visible: root.sky; text: `${root.tr("Feels like %1").arg(root.weather.degrees(root.weather.feelsLike))} · ${Math.round(root.weather.windSpeed / 3.6)} m/s`; px: 11 }
            Item { width: 1; height: 18 }
            Row {
                spacing: 8
                Repeater {
                    model: root.weather.forecast.slice(1, 5)
                    Column {
                        required property var modelData
                        width: 41
                        Lb { anchors.horizontalCenter: parent.horizontalCenter; text: root.spoken.dayName(new Date(modelData.date.replace(/\//g, "-") + "T12:00").getDay(), Locale.ShortFormat); px: 10 }
                        Icon {
                            anchors.horizontalCenter: parent.horizontalCenter
                            topPadding: lead + 6
                            text: root.signOf[modelData.icon] ?? root.signOf.cloud
                            font.pixelSize: 24
                            layer.enabled: true
                            layer.effect: Dm { step: 2 }
                        }
                        Lb { anchors.horizontalCenter: parent.horizontalCenter; topPadding: 6; text: root.weather.degrees(modelData.maxTemp) || "--"; px: 11; color: Theme.fg }
                        Lb { anchors.horizontalCenter: parent.horizontalCenter; text: root.weather.degrees(modelData.minTemp) || "--"; px: 11 }
                    }
                }
            }
        }
    }

    Component {
        id: perfC
        Column {
            width: Math.max(300, gauges.implicitWidth)
            Row {
                id: gauges

                spacing: 18
                Gauge { on: root.open; f: root.system.cpuPercent; label: `cpu · ${Math.round(root.system.cpuTemp)}°` }
                Gauge { on: root.open; f: root.system.memPercent; label: `mem · ${(root.system.memUsed / 1073741824).toFixed(1)}g` }
                Gauge {
                    on: root.open
                    f: root.system.hasGpu ? root.system.gpuPercent : root.system.storagePercent
                    label: root.system.hasGpu ? `gpu · ${Math.round(root.system.gpuTemp)}°` : root.tr("Disk")
                }
            }
            Item { width: 1; height: 18 }
            Row {
                spacing: 14
                Column {
                    id: programs
                    readonly property real room: root.bodyHeight + 8 - gauges.height - 18 - heading.height
                    width: 160
                    spacing: 4
                    Lb { id: heading; bottomPadding: 2; text: root.tr("Processes"); px: 10 }
                    Repeater {
                        model: Math.max(0, Math.min(root.busiest.length, Math.floor(programs.room / (heading.contentHeight + programs.spacing))))
                        Row {
                            id: program
                            required property int index
                            readonly property var task: root.busiest[program.index] ?? ({ name: "", cpu: 0 })
                            spacing: 6
                            Lb { width: 78; elide: Text.ElideRight; text: program.task.name; px: 10; color: Theme.fg }
                            Lb { width: 34; horizontalAlignment: Text.AlignRight; text: Math.round(program.task.cpu) + "%"; px: 10 }
                            Seg { anchors.verticalCenter: parent.verticalCenter; width: 36; height: 5; n: 6; spacing: 3; f: program.task.cpu / 100 }
                        }
                    }
                }
                Column {
                    width: 126
                    spacing: 6
                    Lb { text: [root.tr("Cores"), root.system.load.speed > 0 ? `${(root.system.load.speed / 1e9).toFixed(1)} ghz` : ""].filter(Boolean).join(" · "); px: 10 }
                    Row {
                        id: cores
                        readonly property int n: Math.max(1, root.columns.length)
                        readonly property real d: Math.min((126 - (n - 1) * spacing) / n, (86 - 7 * spacing) / 8)
                        width: n * d + (n - 1) * spacing
                        anchors.horizontalCenter: parent.horizontalCenter
                        spacing: 3
                        Repeater {
                            model: cores.n
                            Column {
                                id: core
                                required property int index
                                readonly property int lvl: Math.round(1 + 7 * (root.columns[index] ?? 0) / 100)
                                spacing: 3
                                Repeater {
                                    model: 8
                                    Rectangle {
                                        required property int index
                                        readonly property int up: 8 - index
                                        width: cores.d
                                        height: cores.d
                                        radius: cores.d / 2
                                        color: up === core.lvl ? Theme.fg : up < core.lvl ? Theme.grey : Theme.s2
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    Component {
        id: netC
        Column {
            width: 176
            Lb { width: parent.width; elide: Text.ElideRight; text: `${root.tr("Network")} · ${root.services.network.name || root.tr("Offline")}` }
            Item { width: 1; height: 10 }
            Speed { icon: "\u{F0045}"; b: root.system.netDown }
            Item { width: 1; height: 8 }
            Speed { icon: "\u{F005D}"; b: root.system.netUp }
            Item { width: 1; height: 18 }
            Row {
                id: hist
                readonly property real peak: Math.max(10240, ...root.traffic.map(p => Math.max(p[0], p[1])))
                readonly property real d: (width - 19 * spacing) / 20
                readonly property color offColor: Theme.s2
                width: parent.width
                spacing: 3
                Repeater {
                    model: 20
                    Column {
                        id: ncol
                        required property int index
                        readonly property var p: root.traffic[index - 20 + root.traffic.length] ?? [0, 0]
                        readonly property int rxLvl: Math.ceil(5 * p[0] / hist.peak)
                        readonly property int txLvl: Math.ceil(5 * p[1] / hist.peak)
                        spacing: 3
                        Repeater {
                            model: 10
                            Rectangle {
                                required property int index
                                readonly property bool tx: index >= 5
                                readonly property bool lit: (tx ? index - 4 : 5 - index) <= (tx ? ncol.txLvl : ncol.rxLvl)
                                width: hist.d
                                height: hist.d
                                radius: hist.d / 2
                                color: lit ? (tx ? Theme.grey : Theme.fg) : hist.offColor
                            }
                        }
                    }
                }
            }
        }
    }

    Component {
        id: mediaC
        Column {
            width: 240
            Lb { width: parent.width; elide: Text.ElideRight; text: root.media.identity || root.tr("Silence") }
            Item { width: 1; height: 12 }
            Row {
                spacing: 14
                Item {
                    id: art
                    width: 84
                    height: 84
                    Art {
                        anchors.fill: parent
                        url: root.media.artUrl
                        step: 5
                        RotationAnimation on rotation {
                            running: root.open && root.media.playing && Theme.moving
                            from: 0
                            to: 360
                            duration: 14000
                            loops: Animation.Infinite
                        }
                    }
                }
                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 142
                    Text {
                        width: parent.width
                        wrapMode: Text.Wrap
                        maximumLineCount: 2
                        elide: Text.ElideRight
                        text: root.media.title || root.tr("Nothing is playing")
                        textFormat: Text.PlainText
                        font { family: Theme.ui; pixelSize: 17; weight: Font.DemiBold }
                        color: Theme.fg
                    }
                    Text { textFormat: Text.PlainText; width: parent.width; maximumLineCount: 1; elide: Text.ElideRight; text: root.media.artist; font { family: Theme.ui; pixelSize: 13 } color: Theme.grey }
                }
            }
            Item { width: 1; height: 16 }
            Seg { width: parent.width; height: 6; n: 20; f: played.part }
            Item {
                width: parent.width
                height: 26
                visible: root.media.identity !== ""
                Lb { y: 8; text: played.clock(played.at); px: 11 }
                Lb { y: 8; anchors.right: parent.right; visible: played.known; text: played.clock(played.length); px: 11 }
            }
            Item { width: 1; height: 8 }
            Controls { anchors.horizontalCenter: parent.horizontalCenter; size: 20; play: 48 }
            Item { width: 1; height: 2; visible: stopAfter.visible }
            StopAfter { id: stopAfter; width: parent.width }
        }
    }

    component Gauge: Column {
        id: g
        property real f
        property bool on
        property string label
        spacing: 8
        Item {
            anchors.horizontalCenter: parent.horizontalCenter
            width: 88
            height: 88
            Ring { anchors.fill: parent; n: 32; dot: 4; f: g.on ? g.f : 0 }
            Num { anchors.centerIn: parent; text: Math.round(g.f * 100); font.pixelSize: 30 }
        }
        Lb { anchors.horizontalCenter: parent.horizontalCenter; text: g.label; px: 10 }
    }
    component Speed: Row {
        id: sp
        property string icon
        property real b
        readonly property var v: root.system.speed(b).split(" ")
        spacing: 8
        Icon { anchors.verticalCenter: parent.verticalCenter; text: sp.icon; font.pixelSize: 18 }
        Num { anchors.verticalCenter: parent.verticalCenter; text: sp.v[0]; font.pixelSize: 44 }
        Lb { anchors.verticalCenter: parent.verticalCenter; text: sp.v[1]; px: 11 }
    }
    component Meta: Row {
        id: m
        property string icon
        property string text
        spacing: 8
        Icon { anchors.verticalCenter: parent.verticalCenter; text: m.icon; font.pixelSize: 16 }
        Lb { anchors.verticalCenter: parent.verticalCenter; text: m.text; px: 11 }
    }
}
