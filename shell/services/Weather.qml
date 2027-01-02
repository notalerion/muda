pragma Singleton

import QtQuick
import Quickshell
import Caelestia
import Caelestia.Config
import Caelestia.I18n
import qs.services
import qs.utils

Singleton {
    id: root

    property string city
    property string loc
    property var cc
    property list<var> days
    property list<var> hourlyForecast

    property bool ipApiRequestPending: false
    // Somebody shows the weather, and when it was last read
    property bool asked: false
    property double readAt: 0
    // The place could not be found, such as without internet
    property bool failed: false

    readonly property string icon: cc ? Icons.getWeatherIcon(cc.weatherCode) : "cloud_alert"
    readonly property string description: cc ? getWeatherCondition(cc.weatherCode) : Tr.tr("No weather")
    readonly property string temp: formatTemp(cc?.tempC)
    readonly property string feelsLike: formatTemp(cc?.feelsLikeC)
    readonly property int humidity: cc?.humidity ?? 0
    readonly property real windSpeed: cc?.windSpeed ?? 0
    readonly property string sunrise: cc ? Tr.formatDateTime(new Date(cc.sunrise), Units.twelveHourClock ? "h:mm A" : "h:mm") : "--:--"
    readonly property string sunset: cc ? Tr.formatDateTime(new Date(cc.sunset), Units.twelveHourClock ? "h:mm A" : "h:mm") : "--:--"

    readonly property bool off: !Internet.weather
    // Minutes of the day, -1: not known
    readonly property int rises: minuteOf(cc?.sunrise)
    readonly property int sets: minuteOf(cc?.sunset)
    readonly property var hours: hourlyForecast.slice(0, 8).map(h => ({ hour: h.hour, temp: formatTemp(h.tempC), rain: h.precipChance ?? 0, icon: h.icon }))
    readonly property var forecast: days.map(d => Object.assign({ maxTemp: formatTemp(d.maxTempC), minTemp: formatTemp(d.minTempC) }, d))

    function minuteOf(moment: var): int {
        const time = /(\d+):(\d+)$/.exec(moment ?? "");
        return time ? Number(time[1]) * 60 + Number(time[2]) : -1;
    }

    // 0 at sunrise, 1 at sunset, below and above it is night. NaN: not known
    function daylight(date: date): real {
        return rises >= 0 && sets > rises ? (date.getHours() * 60 + date.getMinutes() - rises) / (sets - rises) : NaN;
    }

    // "9°C" as "9°" where there is little room, "" when it is not known
    function degrees(text: string): string {
        const value = parseInt(text);
        return isNaN(value) ? "" : `${value}°`;
    }

    function formatTemp(temp: var, compact = false): string {
        const unit = GlobalConfig.services.weatherUnits;
        const value = temp !== undefined ? Math.round(Units.toTemperature(temp, unit)) : "--";
        return Units.formatTemp(value, unit, compact);
    }

    function ask(who: string, url: string, done: var, lost: var, headers: var): void {
        const fail = why => {
            console.warn(lc, `${who}: ${why}`);
            lost?.();
        };
        Requests.get(url, text => {
            let said;
            try {
                said = JSON.parse(text);
            } catch (error) {
                return fail(error);
            }
            done(said);
        }, fail, headers);
    }

    // Without a network at login there is no place yet: ask for that first
    function refresh(): void {
        if (!Internet.weather)
            return;
        if (loc)
            fetchWeatherData();
        else if (asked)
            reload();
    }

    function show(): void {
        if (!Internet.quiet)
            Internet.choose("weather", true);
        reload(true);
    }

    function reload(pressed = false): void {
        asked = true;
        const fresh = loc !== "" && Date.now() - readAt < 900000;
        if (!pressed && (fresh || !Internet.weather))
            return;
        const configLocation = GlobalConfig.services.weatherLocation;

        if (configLocation) {
            if (configLocation.indexOf(",") !== -1 && !isNaN(parseFloat(configLocation.split(",")[0]))) {
                loc = configLocation;
                fetchCityFromCoords(configLocation);
            } else {
                fetchCoordsFromCity(configLocation);
            }
        } else if ((!loc || timer.elapsed() > 900) && !ipApiRequestPending) {
            ipApiRequestPending = true;

            ask("ipwho.is", "https://ipwho.is/?fields=success,message,city,latitude,longitude", said => {
                ipApiRequestPending = false;

                const chosenMeanwhile = GlobalConfig.services.weatherLocation;
                if (chosenMeanwhile)
                    return;

                const lat = Number(said.latitude ?? NaN);
                const lon = Number(said.longitude ?? NaN);
                if (said.success !== true || !Number.isFinite(lat) || !Number.isFinite(lon)) {
                    console.warn(lc, `ipwho.is: ${said.message ?? "invalid response"}`);
                    failed = true;
                    return;
                }

                city = fixCityName(said.city ?? "");
                timer.restart();
                loc = `${lat},${lon}`;
            }, () => {
                ipApiRequestPending = false;
                failed = true;
            });
        }
    }

    function fixCityName(cityName: string): string {
        if (!cityName)
            return "";
        const mapping = {
            // Polish
            "Poznan": "Poznań",
            "Wroclaw": "Wrocław",
            "Krakow": "Kraków",
            "Gdansk": "Gdańsk",
            "Lodz": "Łódź",
            "Rzeszow": "Rzeszów",
            "Torun": "Toruń",
            "Bialystok": "Białystok",
            "Czestochowa": "Częstochowa",
            "Plock": "Płock",
            "Ruda Slaska": "Ruda Śląska",
            "Dabrowa Gornicza": "Dąbrowa Górnicza",
            "Elblag": "Elbląg",
            "Gorzow Wielkopolski": "Gorzów Wielkopolski",
            "Zielona Gora": "Zielona Góra",
            "Slupsk": "Słupsk",

            // German
            "Munchen": "München",
            "Koln": "Köln",
            "Dusseldorf": "Düsseldorf",
            "Nurnberg": "Nürnberg",

            // French & Spanish & Portuguese
            "Sao Paulo": "São Paulo",
            "Montreal": "Montréal",
            "Quebec": "Québec",
            "Bogota": "Bogotá",
            "Medellin": "Medellín",
            "Cordoba": "Córdoba",

            // Turkish
            "Istanbul": "İstanbul",
            "Izmir": "İzmir",

            // Scandinavian & others
            "Malmo": "Malmö",
            "Goteborg": "Göteborg",
            "Zurich": "Zürich",
            "Geneve": "Genève"
        };
        return mapping[cityName] || cityName;
    }

    function fetchCityFromCoords(coords: string): void {
        if (!cities.settled)
            cities.waitForJob();
        if (cities.stored[coords]) {
            city = cities.stored[coords];
            return;
        }

        const [lat, lon] = coords.split(",").map(s => s.trim());
        const unknown = () => city = Tr.trCtx("Unknown city", "weather location unavailable");
        ask("nominatim", `https://nominatim.openstreetmap.org/reverse?lat=${lat}&lon=${lon}&format=geocodejson&accept-language=${language}`, said => {
            const geo = said.features?.[0]?.properties.geocoding;
            const found = geo?.type === "city" ? geo.name : geo?.city;
            if (!found)
                return unknown();
            city = fixCityName(found);
            cities.change({
                [coords]: city
            });
        }, unknown, {
            "User-Agent": `caelestia-shell/${CUtils.version} (+https://github.com/caelestia-dots/shell)`
        });
    }

    readonly property string language: Tr.locale.name.split("_")[0] || "en"

    function fetchCoordsFromCity(cityName: string): void {
        ask("geocoding", `https://geocoding-api.open-meteo.com/v1/search?name=${encodeURIComponent(cityName)}&count=1&language=${language}&format=json`, said => {
            const place = said.results?.[0];
            if (place) {
                loc = `${place.latitude},${place.longitude}`;
                city = fixCityName(place.name);
            } else {
                loc = "";
                failed = true;
            }
        }, () => failed = true);
    }

    function fetchWeatherData(): void {
        const url = getWeatherUrl();
        if (url === "")
            return;

        ask("open-meteo", url, json => {
            if (!json.current || !json.daily)
                return;

            readAt = Date.now();
            cc = {
                weatherCode: json.current.weather_code,
                tempC: json.current.temperature_2m,
                feelsLikeC: json.current.apparent_temperature,
                humidity: json.current.relative_humidity_2m,
                windSpeed: json.current.wind_speed_10m,
                isDay: json.current.is_day,
                sunrise: json.daily.sunrise[0].replace("T", " "),
                sunset: json.daily.sunset[0].replace("T", " ")
            };

            const daily = json.daily;
            days = daily.time.map((date, i) => ({
                        date: date.replace(/-/g, "/"),
                        maxTempC: daily.temperature_2m_max[i],
                        minTempC: daily.temperature_2m_min[i],
                        weatherCode: daily.weather_code[i],
                        icon: Icons.getWeatherIcon(daily.weather_code[i])
                    }));

            const hourly = json.hourly;
            const now = Date.now();
            const placeAhead = (json.utc_offset_seconds ?? 0) * 1000;
            hourlyForecast = hourly.time.map((timestamp, i) => ({
                        timestamp,
                        at: Date.parse(`${timestamp}Z`) - placeAhead,
                        i
                    })).filter(h => h.at >= now).map(({ timestamp, i }) => ({
                        timestamp,
                        hour: Number(timestamp.slice(11, 13)),
                        tempC: Math.round(hourly.temperature_2m[i]),
                        precipChance: hourly.precipitation_probability[i],
                        weatherCode: hourly.weather_code[i],
                        icon: Icons.getWeatherIcon(hourly.weather_code[i])
                    }));
        });
    }

    function getWeatherUrl(): string {
        if (!loc || loc.indexOf(",") === -1)
            return "";

        const [lat, lon] = loc.split(",").map(s => s.trim());
        const baseUrl = "https://api.open-meteo.com/v1/forecast";
        const params = ["latitude=" + lat, "longitude=" + lon, "hourly=weather_code,temperature_2m,precipitation_probability", "daily=weather_code,temperature_2m_max,temperature_2m_min,sunrise,sunset", "current=temperature_2m,relative_humidity_2m,apparent_temperature,is_day,weather_code,wind_speed_10m", "timezone=auto", "forecast_days=7"];

        return baseUrl + "?" + params.join("&");
    }

    readonly property var conditions: ({
            "0": Tr.tr("Clear"),
            "1": Tr.tr("Clear"),
            "2": Tr.tr("Partly cloudy"),
            "3": Tr.tr("Overcast"),
            "45": Tr.tr("Fog"),
            "48": Tr.tr("Fog"),
            "51": Tr.tr("Drizzle"),
            "53": Tr.tr("Drizzle"),
            "55": Tr.tr("Drizzle"),
            "56": Tr.tr("Freezing drizzle"),
            "57": Tr.tr("Freezing drizzle"),
            "61": Tr.tr("Light rain"),
            "63": Tr.tr("Rain"),
            "65": Tr.tr("Heavy rain"),
            "66": Tr.tr("Light rain"),
            "67": Tr.tr("Heavy rain"),
            "71": Tr.tr("Light snow"),
            "73": Tr.tr("Snow"),
            "75": Tr.tr("Heavy snow"),
            "77": Tr.tr("Snow"),
            "80": Tr.tr("Light rain"),
            "81": Tr.tr("Rain"),
            "82": Tr.tr("Heavy rain"),
            "85": Tr.tr("Light snow showers"),
            "86": Tr.tr("Heavy snow showers"),
            "95": Tr.tr("Thunderstorm"),
            "96": Tr.tr("Thunderstorm with hail"),
            "99": Tr.tr("Thunderstorm with hail")
        })

    function getWeatherCondition(code: string): string {
        return conditions[code] ?? Tr.trCtx("Unknown", "weather condition");
    }

    onLocChanged: fetchWeatherData()

    readonly property bool allowed: Internet.weather

    onAllowedChanged: {
        if (allowed && asked && !cc)
            refresh();
    }

    Connections {
        function onWeatherLocationChanged(): void {
            root.loc = "";
            root.reload();
        }

        target: GlobalConfig.services
    }

    Timer {
        interval: Nmcli.metered ? 10800000 : 3600000
        running: root.asked && root.allowed && root.online
        repeat: true
        onTriggered: root.refresh()
    }

    readonly property bool online: Nmcli.isConnected && ["full", "unknown"].includes(Nmcli.connectivity)

    onOnlineChanged: {
        if (online && asked && Date.now() - readAt > 3600000)
            refresh();
    }

    ElapsedTimer {
        id: timer
    }

    Kept {
        id: cities

        name: "cities"
        folder: Paths.cache
    }

    LoggingCategory {
        id: lc

        name: "caelestia.qml.services.weather"
        defaultLogLevel: LoggingCategory.Info
    }
}
