// SPDX-License-Identifier: GPL-3.0-or-later
// From: upstream/glyph-rice/config/quickshell/glyph/home/Home.qml
import QtQuick
import "../kit"
import "../kit/dot" as Dot
import "../kit/sky.js" as SkyKind

Item {
    id: root

    property var w
    readonly property color ink: root.w.look.fg
    readonly property var services: root.w.services
    readonly property var weather: root.services.weather
    readonly property bool sky: Boolean(root.weather?.temp) && !root.weather.temp.startsWith("--")
    readonly property int hour: now.date.getHours()
    readonly property string hello: root.hour < 5 ? root.w.tr("Good night") : root.hour < 12 ? root.w.tr("Good morning") : root.hour < 18 ? root.w.tr("Good afternoon") : root.w.tr("Good evening")
    readonly property string name: String(root.services.system?.displayName ?? "").trim().split(/\s+/)[0]
    readonly property int notes: root.services.notifications?.count ?? 0
    readonly property var buds: (root.services.bluetooth?.devices ?? []).find(d => d.connected && d.battery >= 0) ?? null

    Component.onCompleted: root.weather?.reload()

    Now {
        id: now

        live: root.w.live
    }

    component Line: Text {
        width: root.width
        textFormat: Text.PlainText
        elide: Text.ElideRight
        font { family: Dot.Face.ui; pixelSize: 54; weight: Font.Light; letterSpacing: -1 }
        color: Dot.Face.fg
    }
    component Meta: Row {
        id: meta

        property string sign
        property string text

        spacing: 10

        Dot.Sign {
            anchors.verticalCenter: parent.verticalCenter
            text: meta.sign
            font.pixelSize: 16
        }
        Dot.Lb {
            anchors.verticalCenter: parent.verticalCenter
            w: root.w
            text: meta.text
        }
    }

    Line {
        text: root.name ? `${root.hello},` : root.hello
    }
    Line {
        y: 64
        text: root.name ? `${root.name}.` : ""
        color: Dot.Face.grey
    }
    Row {
        x: 2
        y: 140
        spacing: 28

        Meta {
            sign: "\u{F009A}"
            text: root.notes === 1 ? root.w.tr("1 notification") : root.w.tr("%1 notifications").arg(root.notes)
        }
        Meta {
            visible: root.sky
            sign: SkyKind.sign(root.weather?.icon ?? "", root.hour < 7 || root.hour >= 20)
            text: `${SkyKind.bare(root.weather?.temp ?? "")} ${root.weather?.description ?? ""}`
        }
        Meta {
            visible: root.buds !== null
            sign: "\u{F02CB}"
            text: `${String(root.buds?.name ?? "").slice(0, 24)} · ${Math.round((root.buds?.battery ?? 0) * 100)}%`
        }
    }
}
