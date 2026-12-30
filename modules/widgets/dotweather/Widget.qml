// SPDX-License-Identifier: GPL-3.0-or-later
// From: upstream/glyph-rice/config/quickshell/glyph/home/Home.qml
import QtQuick
import "../kit"
import "../kit/dot" as Dot
import "../kit/sky.js" as SkyKind

Dot.Plate {
    id: root

    property var w
    readonly property color ink: root.w.look.fg
    readonly property var weather: root.w.services.weather
    readonly property bool known: Boolean(root.weather?.temp) && !root.weather.temp.startsWith("--")
    readonly property var today: root.weather?.forecast?.[0] ?? null
    readonly property int hour: now.date.getHours()

    round: true
    Component.onCompleted: root.weather?.reload()

    Now {
        id: now

        live: root.w.live
    }

    Column {
        anchors.centerIn: parent

        Dot.Sign {
            anchors.horizontalCenter: parent.horizontalCenter
            text: SkyKind.sign(root.known ? root.weather.icon : "", root.hour < 7 || root.hour >= 20)
            font.pixelSize: 78
            layer.enabled: true
            layer.effect: Dot.Dm {
                step: 4
            }
        }
        Dot.Num {
            anchors.horizontalCenter: parent.horizontalCenter
            topPadding: lead + 6
            text: root.known ? SkyKind.bare(root.weather.temp) : "--"
            font.pixelSize: 66
        }
        Dot.Lb {
            id: line

            readonly property string whole: root.known && root.today ? `${root.weather.description} · ${SkyKind.bare(root.today.minTemp)}/${SkyKind.bare(root.today.maxTemp)}` : ""

            anchors.horizontalCenter: parent.horizontalCenter
            topPadding: 8
            w: root.w
            width: Math.min(implicitWidth, 148)
            elide: Text.ElideRight
            text: !root.known ? root.w.tr("no weather") : line.whole && metrics.advanceWidth <= 148 ? line.whole : root.weather.description

            TextMetrics {
                id: metrics

                font: line.font
                text: line.whole
            }
        }
    }
}
