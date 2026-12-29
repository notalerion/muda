// SPDX-License-Identifier: GPL-3.0-or-later
// Nothing/Glyph Weather widget card: Doto temperature, condition-accurate monochrome glyphs
// (for current conditions AND every forecast day), humidity/wind/sunrise, and reload action.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import "../../../styles/nothing"

Rectangle {
    id: weatherCard

    required property var services
    required property GlyphTheme theme

    readonly property string rawTemp: String(weatherCard.services?.weather?.temp ?? "")
    readonly property bool hasWeather: weatherCard.rawTemp !== ""
        && weatherCard.rawTemp !== "--"
        && !weatherCard.rawTemp.startsWith("--")
    readonly property string cityText: String(weatherCard.services?.weather?.city ?? "")
    readonly property string descText: String(weatherCard.services?.weather?.description ?? "")
    readonly property string feelsLikeText: String(weatherCard.services?.weather?.feelsLike ?? "")
    readonly property int humidityVal: Number(weatherCard.services?.weather?.humidity ?? 0)
    readonly property real windVal: Number(weatherCard.services?.weather?.windSpeed ?? 0)
    readonly property string sunriseText: String(weatherCard.services?.weather?.sunrise ?? "")
    readonly property var forecastList: {
        const raw = weatherCard.services?.weather?.forecast;
        return Array.isArray(raw) ? raw.slice(0, 5) : [];
    }
    readonly property bool isNightHour: {
        const h = Number(weatherCard.services?.clock?.hours ?? 12);
        return h < 6 || h >= 20;
    }
    readonly property string currentIconKey: String(weatherCard.services?.weather?.icon ?? "")
    readonly property int currentWeatherCode: {
        const raw = weatherCard.services?.weather?.weatherCode;
        return (raw !== undefined && raw !== null && Number.isFinite(Number(raw))) ? Number(raw) : -1;
    }
    readonly property string heroKind: weatherCard.conditionKind(
        weatherCard.currentIconKey,
        weatherCard.currentWeatherCode,
        weatherCard.isNightHour,
        weatherCard.hasWeather
    )

    function tr(text: string): string {
        return weatherCard.services?.i18n ? weatherCard.services.i18n.tr(text) : text;
    }

    function conditionKind(iconKey: string, code: int, isNight: bool, available: bool): string {
        const key = String(iconKey ?? "").toLowerCase();
        if (!available || key === "cloud_alert" || key === "offline")
            return "offline";
        if (key === "thunderstorm" || key === "storm")
            return "storm";
        if (key === "cloudy_snowing" || key === "snowing_heavy" || key === "snow")
            return "snow";
        if (key === "rainy" || key === "rain" || key === "drizzle" || key === "showers")
            return "rain";
        if (key === "foggy" || key === "fog" || key === "mist")
            return "fog";
        if (key === "cloud" || key === "cloudy" || key === "overcast")
            return "cloudy";
        if (key === "partly_cloudy_day" || key === "partly_cloudy")
            return isNight ? "cloudy" : "partly";
        if (key === "clear_day" || key === "clear" || key === "sunny")
            return isNight ? "moon" : "sun";

        if (code >= 95)
            return "storm";
        if ((code >= 71 && code <= 77) || code === 85 || code === 86)
            return "snow";
        if ((code >= 51 && code <= 67) || (code >= 80 && code <= 82))
            return "rain";
        if (code === 45 || code === 48)
            return "fog";
        if (code === 3)
            return "cloudy";
        if (code === 2)
            return isNight ? "cloudy" : "partly";
        if (code === 0 || code === 1)
            return isNight ? "moon" : "sun";

        return "cloudy";
    }

    function shortDayLabel(dateStr: string): string {
        if (!dateStr)
            return "";
        const d = new Date(dateStr);
        if (isNaN(d.getTime()))
            return dateStr.slice(-5);
        const loc = Qt.locale(String(weatherCard.services?.i18n?.locale || "en_US"));
        return loc.toString(d, "ddd").toUpperCase();
    }

    implicitHeight: bodyCol.implicitHeight + 32
    radius: 24
    color: weatherCard.theme.s1
    border {
        width: 1
        color: weatherCard.theme.s3
    }

    ColumnLayout {
        id: bodyCol

        anchors {
            left: parent.left
            right: parent.right
            top: parent.top
            margins: 16
        }
        spacing: 12

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            GlyphLabel {
                text: weatherCard.tr("weather")
                px: 10
                color: weatherCard.theme.grey
            }

            Item {
                Layout.fillWidth: true
            }

            GlyphLabel {
                Layout.maximumWidth: 160
                elide: Text.ElideRight
                text: weatherCard.cityText !== "" ? weatherCard.cityText : weatherCard.tr("local")
                px: 10
                color: weatherCard.theme.fg
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 14

            WeatherGlyph {
                Layout.alignment: Qt.AlignVCenter
                kind: weatherCard.heroKind
                fgColor: weatherCard.theme.fg
                muteColor: weatherCard.theme.mute
                accentColor: weatherCard.theme.accent
                glyphSize: 44
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 4

                GlyphNum {
                    text: weatherCard.hasWeather ? weatherCard.rawTemp : "--°"
                    px: 34
                    color: weatherCard.theme.fg
                }

                GlyphLabel {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    text: weatherCard.hasWeather
                        ? (weatherCard.descText !== "" ? weatherCard.descText : weatherCard.tr("current"))
                        : weatherCard.tr("unavailable")
                    px: 10
                    color: weatherCard.theme.grey
                }
            }

            Rectangle {
                visible: !weatherCard.hasWeather
                Layout.alignment: Qt.AlignVCenter
                radius: 14
                color: retryMa.containsMouse ? weatherCard.theme.fg : weatherCard.theme.s2
                border {
                    width: 1
                    color: retryMa.containsMouse ? weatherCard.theme.fg : weatherCard.theme.s3
                }
                implicitWidth: retryLbl.implicitWidth + 18
                implicitHeight: 28

                GlyphLabel {
                    id: retryLbl

                    anchors.centerIn: parent
                    text: weatherCard.tr("refresh")
                    px: 10
                    color: retryMa.containsMouse ? weatherCard.theme.ink : weatherCard.theme.fg
                }

                MouseArea {
                    id: retryMa

                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (weatherCard.services?.weather?.reload)
                            weatherCard.services.weather.reload();
                    }
                }
            }

            ColumnLayout {
                visible: weatherCard.hasWeather && weatherCard.feelsLikeText !== ""
                Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
                spacing: 2

                GlyphLabel {
                    Layout.alignment: Qt.AlignRight
                    text: weatherCard.tr("feels")
                    px: 9
                    color: weatherCard.theme.grey
                }

                GlyphNum {
                    Layout.alignment: Qt.AlignRight
                    text: weatherCard.feelsLikeText
                    px: 18
                    color: weatherCard.theme.fg
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            MetricChip {
                Layout.fillWidth: true
                label: weatherCard.tr("hum")
                value: weatherCard.hasWeather ? `${weatherCard.humidityVal}%` : "--%"
            }

            MetricChip {
                Layout.fillWidth: true
                label: weatherCard.tr("wind")
                value: weatherCard.hasWeather ? `${Math.round(weatherCard.windVal)} km/h` : "--"
            }

            MetricChip {
                Layout.fillWidth: true
                label: weatherCard.tr("sun")
                value: (weatherCard.sunriseText !== "" && weatherCard.sunriseText !== "--:--")
                    ? weatherCard.sunriseText
                    : "--:--"
            }
        }

        RowLayout {
            visible: weatherCard.forecastList.length > 0
            Layout.fillWidth: true
            spacing: 6

            Repeater {
                model: weatherCard.forecastList.length

                delegate: Rectangle {
                    id: dayTile

                    required property int index

                    readonly property var entry: weatherCard.forecastList[dayTile.index] ?? ({})
                    readonly property string dayKind: weatherCard.conditionKind(
                        String(dayTile.entry?.icon ?? ""),
                        (dayTile.entry?.weatherCode !== undefined && dayTile.entry?.weatherCode !== null)
                            ? Number(dayTile.entry.weatherCode)
                            : -1,
                        false,
                        true
                    )

                    Layout.fillWidth: true
                    implicitHeight: 74
                    radius: 14
                    color: weatherCard.theme.s2
                    border {
                        width: 1
                        color: weatherCard.theme.s3
                    }

                    ColumnLayout {
                        anchors {
                            fill: parent
                            margins: 6
                        }
                        spacing: 4

                        GlyphLabel {
                            Layout.alignment: Qt.AlignHCenter
                            text: weatherCard.shortDayLabel(String(dayTile.entry?.date ?? ""))
                            px: 9
                            color: weatherCard.theme.grey
                        }

                        WeatherGlyph {
                            Layout.alignment: Qt.AlignHCenter
                            kind: dayTile.dayKind
                            fgColor: weatherCard.theme.fg
                            muteColor: weatherCard.theme.mute
                            accentColor: weatherCard.theme.accent
                            glyphSize: 20
                        }

                        Text {
                            Layout.alignment: Qt.AlignHCenter
                            textFormat: Text.PlainText
                            text: String(dayTile.entry?.maxTemp ?? "--")
                            color: weatherCard.theme.fg
                            font {
                                family: weatherCard.theme.fonts.mono
                                pixelSize: 11
                            }
                        }
                    }
                }
            }
        }
    }

    component MetricChip: Rectangle {
        id: mChip

        required property string label
        required property string value

        implicitHeight: 46
        radius: 14
        color: weatherCard.theme.s2
        border {
            width: 1
            color: weatherCard.theme.s3
        }

        ColumnLayout {
            anchors {
                fill: parent
                leftMargin: 10
                rightMargin: 10
                topMargin: 6
                bottomMargin: 6
            }
            spacing: 2

            GlyphLabel {
                Layout.fillWidth: true
                elide: Text.ElideRight
                text: mChip.label
                px: 9
                color: weatherCard.theme.grey
            }

            Text {
                Layout.fillWidth: true
                textFormat: Text.PlainText
                elide: Text.ElideRight
                text: mChip.value
                color: weatherCard.theme.fg
                font {
                    family: weatherCard.theme.fonts.mono
                    pixelSize: 12
                }
            }
        }
    }

    // Dot-matrix weather icon fetched from dotware (GPL-3.0, see README.md), tinted to theme fg/mute.
    component WeatherGlyph: Item {
        id: wGlyph

        required property string kind
        required property color fgColor
        required property color muteColor
        required property color accentColor
        property int glyphSize: 32

        readonly property color tintColor: wGlyph.kind === "offline"
            ? wGlyph.muteColor
            : (wGlyph.kind === "storm" ? wGlyph.accentColor : wGlyph.fgColor)

        implicitWidth: wGlyph.glyphSize
        implicitHeight: wGlyph.glyphSize

        Image {
            id: rawIcon

            anchors.fill: parent
            source: Qt.resolvedUrl("icons/" + wGlyph.kind + ".svg")
            sourceSize.width: Math.max(22, wGlyph.glyphSize * 2)
            sourceSize.height: Math.max(22, wGlyph.glyphSize * 2)
            smooth: true
            visible: false
        }

        MultiEffect {
            anchors.fill: parent
            source: rawIcon
            colorization: 1.0
            colorizationColor: wGlyph.tintColor
        }
    }
}
