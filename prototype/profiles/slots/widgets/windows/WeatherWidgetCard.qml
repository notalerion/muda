// SPDX-License-Identifier: GPL-3.0-only
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../../../styles/windows"

WidgetCardFrame {
    id: weatherCard

    property bool detailsExpanded: false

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
    readonly property bool isNightHour: WIcons.isNight
    readonly property string currentIconKey: String(weatherCard.services?.weather?.icon ?? "")
    readonly property int currentWeatherCode: {
        const raw = weatherCard.services?.weather?.weatherCode;
        return (raw !== undefined && raw !== null && Number.isFinite(Number(raw))) ? Number(raw) : -1;
    }
    readonly property string activeCondition: weatherCard.conditionNameForCode(
        weatherCard.currentIconKey,
        weatherCard.currentWeatherCode
    )
    readonly property bool isStormOrCloudy: /rain|snow|thunder|fog|cloud$/.test(weatherCard.activeCondition)
    readonly property string displayDesc: (/clear/.test(weatherCard.currentIconKey) && !weatherCard.isNightHour)
        ? weatherCard.tr("Sunny")
        : weatherCard.descText
    readonly property string heroPicture: weatherCard.weatherPictureFor(
        weatherCard.currentIconKey,
        weatherCard.currentWeatherCode,
        weatherCard.isNightHour,
        weatherCard.hasWeather
    )
    readonly property string rangeSummary: {
        if (weatherCard.forecastList.length > 0) {
            const today = weatherCard.forecastList[0] ?? ({});
            const hi = today.maxTemp !== undefined && today.maxTemp !== null ? String(today.maxTemp) : "";
            const lo = today.minTemp !== undefined && today.minTemp !== null ? String(today.minTemp) : "";
            if (hi !== "" && lo !== "")
                return `H ${hi}°  L ${lo}°`;
        }
        if (weatherCard.feelsLikeText !== "")
            return `${weatherCard.tr("Feels like")} ${weatherCard.feelsLikeText}`;
        return "";
    }

    // Windows 11 atmospheric sky palette by weather condition, time of day and theme mode
    readonly property color skyTopColor: {
        if (!weatherCard.hasWeather)
            return Looks.colors.bg2;
        if (Looks.dark) {
            if (weatherCard.isNightHour)
                return "#153259";
            if (weatherCard.isStormOrCloudy)
                return "#1F3B58";
            return "#194A84";
        }
        if (weatherCard.isStormOrCloudy)
            return "#BFD6EE";
        return "#AED7F7";
    }
    readonly property color skyBottomColor: {
        if (!weatherCard.hasWeather)
            return Looks.colors.bg2;
        if (Looks.dark) {
            if (weatherCard.isNightHour)
                return "#0D203B";
            if (weatherCard.isStormOrCloudy)
                return "#14273C";
            return "#102F58";
        }
        if (weatherCard.isStormOrCloudy)
            return "#DEEAF7";
        return "#D5ECFD";
    }
    readonly property color skyFgColor: !weatherCard.hasWeather
        ? Looks.colors.fg
        : (Looks.dark ? "#FFFFFF" : "#0C2139")
    readonly property color skySubfgColor: !weatherCard.hasWeather
        ? Looks.colors.subfg
        : (Looks.dark ? "#CAE0F7" : "#2D4E73")
    readonly property color glassPillColor: !weatherCard.hasWeather
        ? Looks.colors.bg0Base
        : (Looks.dark ? "#1DFFFFFF" : "#78FFFFFF")
    readonly property color glassPillHoverColor: !weatherCard.hasWeather
        ? Looks.colors.bg1Hover
        : (Looks.dark ? "#2EFFFFFF" : "#9EFFFFFF")
    readonly property color glassBorderColor: !weatherCard.hasWeather
        ? Looks.colors.bg2Border
        : (Looks.dark ? "#26FFFFFF" : "#24003D7A")

    function conditionNameForCode(iconKey: string, code: int): string {
        const key = String(iconKey ?? "").toLowerCase();
        if (key !== "" && key !== "air")
            return key;
        if (code >= 95)
            return "thunderstorm";
        if ((code >= 71 && code <= 77) || code === 85 || code === 86)
            return "cloudy_snowing";
        if ((code >= 51 && code <= 67) || (code >= 80 && code <= 82))
            return "rainy";
        if (code === 45 || code === 48)
            return "foggy";
        if (code === 3)
            return "cloud";
        if (code === 2)
            return "partly_cloudy_day";
        if (code === 0 || code === 1)
            return "clear_day";
        return "cloud";
    }

    function weatherPictureFor(iconKey: string, code: int, isNight: bool, available: bool): string {
        const key = String(iconKey ?? "").toLowerCase();
        if (!available || key === "cloud_alert" || key === "cloud_off")
            return "";
        return WIcons.weatherPicture(weatherCard.conditionNameForCode(key, code), isNight);
    }

    function shortDayLabel(dateStr: string): string {
        if (!dateStr)
            return "";
        const d = new Date(dateStr);
        if (isNaN(d.getTime()))
            return dateStr.slice(-5);
        const loc = Qt.locale(String(weatherCard.services?.i18n?.locale || "en_US"));
        return loc.toString(d, "ddd");
    }

    title: weatherCard.hasWeather && weatherCard.cityText !== ""
        ? weatherCard.cityText
        : weatherCard.tr("Weather")
    titleChevron: weatherCard.hasWeather
    iconSource: weatherCard.heroPicture
    iconName: weatherCard.heroPicture === "" ? "cloud-off" : ""
    iconFilled: false
    cardColorTop: weatherCard.skyTopColor
    cardColorBottom: weatherCard.skyBottomColor
    cardBorderColor: weatherCard.glassBorderColor
    fgColor: weatherCard.skyFgColor
    subfgColor: weatherCard.skySubfgColor

    RowLayout {
        Layout.fillWidth: true
        spacing: 12

        Item {
            Layout.alignment: Qt.AlignVCenter
            implicitWidth: 48
            implicitHeight: 48

            Image {
                anchors.fill: parent
                visible: weatherCard.heroPicture !== ""
                asynchronous: true
                cache: true
                source: weatherCard.heroPicture
                sourceSize: Qt.size(96, 96)
                fillMode: Image.PreserveAspectFit
            }

            FluentIcon {
                anchors.centerIn: parent
                visible: weatherCard.heroPicture === ""
                icon: "cloud-off"
                implicitSize: 30
                color: weatherCard.skySubfgColor
            }
        }

        WText {
            Layout.alignment: Qt.AlignVCenter
            text: weatherCard.hasWeather ? weatherCard.rawTemp : "--°"
            font.pixelSize: 38
            font.weight: Looks.font.weight.stronger
            color: weatherCard.skyFgColor
        }

        Item {
            Layout.fillWidth: true
        }

        ColumnLayout {
            visible: weatherCard.hasWeather
            Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
            Layout.maximumWidth: 132
            spacing: 2

            WText {
                Layout.alignment: Qt.AlignRight
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignRight
                elide: Text.ElideRight
                text: weatherCard.displayDesc !== "" ? weatherCard.displayDesc : weatherCard.tr("Current conditions")
                color: weatherCard.skyFgColor
                font.pixelSize: 13
                font.weight: Looks.font.weight.strong
            }

            WText {
                visible: weatherCard.rangeSummary !== ""
                Layout.alignment: Qt.AlignRight
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignRight
                elide: Text.ElideRight
                text: weatherCard.rangeSummary
                color: weatherCard.skySubfgColor
                font.pixelSize: Looks.font.pixelSize.normal
            }
        }

        WBorderedButton {
            visible: !weatherCard.hasWeather
            Layout.alignment: Qt.AlignVCenter
            implicitHeight: 32
            leftPadding: 12
            rightPadding: 12
            text: weatherCard.tr("Refresh")
            onClicked: {
                if (weatherCard.services?.weather?.reload)
                    weatherCard.services.weather.reload();
            }
        }
    }

    WText {
        visible: !weatherCard.hasWeather
        Layout.fillWidth: true
        text: weatherCard.tr("Weather unavailable")
        color: weatherCard.skySubfgColor
        font.pixelSize: Looks.font.pixelSize.normal
    }

    RowLayout {
        visible: weatherCard.hasWeather && !weatherCard.compactCard && weatherCard.forecastList.length > 0
        Layout.fillWidth: true
        spacing: 6

        Repeater {
            model: weatherCard.forecastList.length

            delegate: Rectangle {
                id: dayPill

                required property int index

                readonly property var entry: weatherCard.forecastList[dayPill.index] ?? ({})

                Layout.fillWidth: true
                implicitHeight: 74
                radius: 6
                color: weatherCard.glassPillColor

                ColumnLayout {
                    anchors {
                        fill: parent
                        margins: 5
                    }
                    spacing: 3

                    WText {
                        Layout.alignment: Qt.AlignHCenter
                        text: weatherCard.shortDayLabel(String(dayPill.entry?.date ?? ""))
                        color: weatherCard.skySubfgColor
                        font.pixelSize: Looks.font.pixelSize.normal
                    }

                    Image {
                        Layout.alignment: Qt.AlignHCenter
                        Layout.preferredWidth: 22
                        Layout.preferredHeight: 22
                        asynchronous: true
                        cache: true
                        source: weatherCard.weatherPictureFor(
                            String(dayPill.entry?.icon ?? ""),
                            (dayPill.entry?.weatherCode !== undefined && dayPill.entry?.weatherCode !== null)
                                ? Number(dayPill.entry.weatherCode)
                                : -1,
                            false,
                            true
                        )
                        sourceSize: Qt.size(44, 44)
                        fillMode: Image.PreserveAspectFit
                    }

                    WText {
                        Layout.alignment: Qt.AlignHCenter
                        text: dayPill.entry?.maxTemp !== undefined ? `${dayPill.entry.maxTemp}°` : "--"
                        color: weatherCard.skyFgColor
                        font.pixelSize: Looks.font.pixelSize.normal
                        font.weight: Looks.font.weight.strong
                    }
                }
            }
        }
    }

    RowLayout {
        visible: weatherCard.hasWeather && weatherCard.detailsExpanded
        Layout.fillWidth: true
        spacing: 8

        MetricTile {
            Layout.fillWidth: true
            label: weatherCard.tr("Humidity")
            value: `${weatherCard.humidityVal}%`
        }

        MetricTile {
            Layout.fillWidth: true
            label: weatherCard.tr("Wind")
            value: `${Math.round(weatherCard.windVal)} km/h`
        }

        MetricTile {
            Layout.fillWidth: true
            label: weatherCard.tr("Sun")
            value: (weatherCard.sunriseText !== "" && weatherCard.sunriseText !== "--:--")
                ? weatherCard.sunriseText
                : "--:--"
        }
    }

    Rectangle {
        id: forecastActionBtn

        visible: weatherCard.hasWeather
        Layout.fillWidth: true
        implicitHeight: 32
        radius: 6
        color: forecastBtnMouse.containsMouse ? weatherCard.glassPillHoverColor : weatherCard.glassPillColor
        border {
            width: 1
            color: weatherCard.glassBorderColor
        }

        MouseArea {
            id: forecastBtnMouse

            anchors.fill: parent
            hoverEnabled: true
            onClicked: weatherCard.detailsExpanded = !weatherCard.detailsExpanded
        }

        WText {
            anchors.centerIn: parent
            text: weatherCard.detailsExpanded
                ? weatherCard.tr("Hide details")
                : weatherCard.tr("See full forecast")
            color: weatherCard.skyFgColor
            font.pixelSize: 13
            font.weight: Looks.font.weight.strong
        }
    }

    component MetricTile: Rectangle {
        id: tile

        required property string label
        required property string value

        implicitHeight: 46
        radius: 6
        color: weatherCard.glassPillColor

        ColumnLayout {
            anchors {
                fill: parent
                leftMargin: 10
                rightMargin: 10
                topMargin: 6
                bottomMargin: 6
            }
            spacing: 2

            WText {
                Layout.fillWidth: true
                elide: Text.ElideRight
                text: tile.label
                color: weatherCard.skySubfgColor
                font.pixelSize: Looks.font.pixelSize.normal
            }

            WText {
                Layout.fillWidth: true
                elide: Text.ElideRight
                text: tile.value
                color: weatherCard.skyFgColor
                font.weight: Looks.font.weight.strong
                font.pixelSize: Looks.font.pixelSize.normal
            }
        }
    }
}
