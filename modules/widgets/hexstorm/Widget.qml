// SPDX-License-Identifier: GPL-3.0-or-later
// The next eight hours in a storm glass (kit/shaders/hex-storm.frag): crystals as high as rain is likely, violet and struck by
// lightning where a storm comes. The pointer shows the chance of rain, a click the next days instead
pragma ComponentBehavior: Bound

import QtQuick
import "../kit"

Item {
    id: root

    property var w
    property bool days: false
    readonly property var weather: root.w.services.weather
    readonly property var list: root.days ? (root.weather?.forecast ?? []).slice(0, 7).map(d => {
        const [y, m, n] = String(d.date).split(/\D/).map(Number);
        return { name: root.w.locale.toString(new Date(y, m - 1, n), "ddd").replace(".", ""), temp: root.degrees(d.maxTemp), low: root.degrees(d.minTemp), warm: root.warm(d.maxTemp), rain: root.wet(d.weatherCode), storm: d.weatherCode >= 95 };
    }) : (root.weather?.hours ?? []).slice(0, 8).map(h => ({ name: `${String(h.hour).padStart(2, "0")}h`, temp: root.degrees(h.temp), low: "", warm: root.warm(h.temp), rain: Math.max(0, Math.min(1, h.rain / 100)), storm: h.icon === "thunderstorm" }))
    readonly property bool known: root.list.length > 0

    // How wet a day is by its weather code (WMO)
    function wet(code: int): real {
        return code >= 95 ? 1 : code >= 80 ? 0.75 : code >= 71 ? 0.6 : code >= 65 ? 0.95 : code >= 61 ? 0.65 : code >= 51 ? 0.35 : code >= 45 ? 0.1 : 0;
    }

    // "9°C" to "9°": there is little room
    function degrees(text: var): string {
        return root.weather?.degrees(String(text ?? "")) || "–";
    }

    function warm(text: var): real {
        const n = parseFloat(text), c = String(text).includes("F") ? (n - 32) / 1.8 : n;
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
        id: glass

        property real known: root.known ? 1 : 0
        property real count: Math.max(1, root.list.length)
        property real grown: 1 // after a click the crystals grow anew, in a few drawings
        property real flash: 0
        property real bolt: -1
        property int struck: 0
        property vector4d rainA: root.four(0, h => h.rain * glass.grown)
        property vector4d rainB: root.four(4, h => h.rain * glass.grown)
        property vector4d warmA: root.four(0, h => h.warm)
        property vector4d warmB: root.four(4, h => h.warm)
        property vector4d stormA: root.four(0, h => h.storm ? 1 : 0)
        property vector4d stormB: root.four(4, h => h.storm ? 1 : 0)

        // Lightning comes with the drawings that are made anew now and then, so it needs no timer
        onMoreChanged: {
            if (glass.grown < 1)
                glass.grown = 1 - glass.more / 7;
            if (glass.more === 5) {
                const storms = root.list.map((h, i) => h.storm ? i : -1).filter(i => i >= 0);
                glass.bolt = storms.length > 0 ? storms[glass.struck++ % storms.length] : -1;
            }
            glass.flash = glass.bolt < 0 ? 0 : [0, 0.1, 0.45, 0.15, 0.7, 1][glass.more] ?? 0;
        }
        onMovesChanged: {
            if (glass.moves)
                return;
            glass.grown = 1;
            glass.flash = 0;
        }

        anchors.fill: parent
        w: root.w
        fragmentShader: Qt.resolvedUrl("../kit/shaders/hex-storm.frag.qsb")
    }

    component Words: Ink {
        height: 20
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        font: ({ family: letters.font.family, pixelSize: px, letterSpacing: 1 })
        fontSizeMode: Text.HorizontalFit
        minimumPixelSize: 9
        style: Text.Raised
        styleColor: "#050a18"
    }

    Repeater {
        model: root.list

        Item {
            id: hour

            required property var modelData
            required property int index

            readonly property bool chance: touch.containsMouse && !root.days

            x: 132 + hour.index * hour.width
            width: 396 / root.list.length // as in the shader

            Row {
                x: (hour.width - width) / 2 + (hour.chance ? 0 : 2)
                y: 165
                spacing: 2

                Words {
                    px: hour.chance ? 14 : 17
                    tone: hour.chance ? "#a9e6ff" : "#fff0c4"
                    text: hour.chance ? `${Math.round(hour.modelData.rain * 100)} %` : hour.modelData.temp
                }
                Words {
                    visible: root.days
                    y: 1.5
                    px: 12
                    tone: "#a9e6ff"
                    text: hour.modelData.low
                }
            }
            Words {
                y: 184
                width: hour.width
                px: 12
                tone: hour.modelData.rain >= 0.4 ? "#a9e6ff" : "#e0bd74"
                text: hour.modelData.name.toUpperCase()
            }
        }
    }
    Words {
        visible: !root.known
        x: 122
        y: 174
        width: 416
        px: 17
        tone: "#a9c8f5"
        text: root.days ? root.w.tr("No forecast for the next days") : root.w.tr("No forecast yet")
    }

    MouseArea {
        id: touch

        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: {
            root.days = !root.days;
            if (!glass.moves)
                return;
            glass.grown = 0.1;
            glass.more = 6;
        }
    }
}
