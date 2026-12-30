// SPDX-License-Identifier: GPL-3.0-or-later
// The next eight hours in a tube (kit/shaders/hex-storm.frag): crystals as high as rain is likely, the liquid as warm as the air.
// A click shows the next days instead
pragma ComponentBehavior: Bound

import QtQuick
import "../kit"

Item {
    id: root

    property var w
    property bool days: false
    readonly property var weather: root.w.services.weather
    readonly property var list: root.days ? (root.weather?.forecast ?? []).slice(0, 7).map((d, i) => {
        const [y, m, n] = String(d.date).slice(0, 10).split("-").map(Number);
        return { name: root.w.locale.toString(new Date(y, m - 1, n), "ddd"), temp: String(d.maxTemp), rain: root.wet(d.weatherCode) };
    }) : (root.weather?.hours ?? []).slice(0, 8).map(h => ({ name: `${String(h.hour).padStart(2, "0")}h`, temp: String(h.temp), rain: Math.max(0, Math.min(1, h.rain / 100)) }))
    readonly property bool known: root.list.length > 0

    // How wet a day is by its weather code (WMO)
    function wet(code: int): real {
        return code >= 95 ? 1 : code >= 80 ? 0.75 : code >= 71 ? 0.6 : code >= 65 ? 0.95 : code >= 61 ? 0.65 : code >= 51 ? 0.35 : code >= 45 ? 0.1 : 0;
    }

    function warm(text: string): real {
        const n = parseFloat(text), c = text.includes("F") ? (n - 32) / 1.8 : n;
        return isNaN(c) ? 0.4 : Math.max(0, Math.min(1, (c + 2) / 34));
    }

    function four(from: int, of: var): vector4d {
        const v = i => root.list[i] ? of(root.list[i]) : 0;
        return Qt.vector4d(v(from), v(from + 1), v(from + 2), v(from + 3));
    }

    FontLoader {
        id: letters

        source: Qt.resolvedUrl("../kit/fonts/Marcellus-Regular.ttf")
    }

    Forge {
        property real known: root.known ? 1 : 0
        property vector4d rainA: root.four(0, h => h.rain)
        property vector4d rainB: root.four(4, h => h.rain)
        property vector4d warmA: root.four(0, h => root.warm(h.temp))
        property vector4d warmB: root.four(4, h => root.warm(h.temp))

        width: 620
        height: 200
        w: root.w
        kind: "storm"
    }

    component Words: Ink {
        height: 18
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        font: ({ family: letters.font.family, pixelSize: px, letterSpacing: 0.4 })
        style: Text.Outline
        styleColor: "#071022"
    }

    Repeater {
        model: root.list

        Item {
            id: hour

            required property var modelData
            required property int index

            x: 128 + 46 * hour.index
            width: 46

            Words {
                y: 50
                width: parent.width
                px: 15
                tone: "#fff0c4"
                text: `${parseInt(hour.modelData.temp)}°`
            }
            Words {
                y: 180
                width: parent.width
                px: 14
                tone: hour.modelData.rain >= 0.4 ? "#a9e6ff" : "#e0bd74"
                text: touch.containsMouse ? `${Math.round(hour.modelData.rain * 100)} %` : hour.modelData.name
            }
        }
    }
    Words {
        visible: !root.known
        x: 130
        y: 82
        width: 360
        px: 17
        tone: "#a9c8f5"
        text: root.days ? root.w.tr("No forecast for the next days") : root.w.tr("No forecast yet")
    }

    MouseArea {
        id: touch

        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.days = !root.days
    }
}
