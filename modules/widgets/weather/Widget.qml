// SPDX-License-Identifier: GPL-3.0-or-later
// Data: services.weather (open-meteo.com, free, without a key). Its place is chosen in the settings of the shell
pragma ComponentBehavior: Bound

import QtQuick
import "../kit"

Item {
    id: root

    property var w
    readonly property var weather: root.w.services.weather
    readonly property bool known: Boolean(root.weather?.temp) && !root.weather.temp.startsWith("--")
    readonly property int hour: root.w.live ? new Date().getHours() : 12
    readonly property bool night: root.hour < 7 || root.hour >= 20
    readonly property string heading: root.known ? root.weather.city : ""
    // The sky of Windows; the other styles keep their card
    readonly property var ground: !root.w.look.windows || !root.known ? null : root.w.look.dark ? (root.night ? ["#17315a", "#0d1f3c"] : ["#1d5492", "#15355f"]) : ["#a9d3f5", "#d6ebfc"]
    readonly property var ink: root.w.look.windows && root.ground && root.w.look.dark ? "#ffffff" : root.w.look.fg
    readonly property color soft: root.w.look.windows ? root.w.look.fade(root.w.look.dark ? "#ffffff" : "#10324f", 0.75) : root.w.look.sub
    readonly property color plate: root.ground ? root.w.look.fade("#ffffff", root.w.look.dark ? 0.1 : 0.45) : root.w.look.tile
    readonly property var days: (root.weather?.forecast ?? []).slice(0, 7)
    readonly property var hours: (root.weather?.hours ?? []).slice(0, 5)

    // Without the letter of the unit
    function bare(degrees: var): string {
        return typeof degrees === "number" ? `${Math.round(degrees)}°` : String(degrees).replace(/[CF]$/, "");
    }

    function dayName(date: string, i: int): string {
        return i === 0 ? root.w.tr("Today") : root.w.locale.toString(new Date(date.replace(/-/g, "/")), "ddd");
    }

    Component.onCompleted: root.weather?.reload()

    Item {
        id: now

        width: parent.width
        height: 56
        visible: root.known

        Sky {
            id: sky

            anchors.verticalCenter: parent.verticalCenter
            size: 48
            name: root.weather?.icon ?? ""
            night: root.night
            color: root.ink
        }

        Num {
            x: 58
            anchors.verticalCenter: parent.verticalCenter
            px: 36
            color: root.ink
            text: root.bare(root.weather?.temp ?? "")
        }

        Column {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            width: 124

            Txt {
                width: parent.width
                horizontalAlignment: Text.AlignRight
                strong: true
                color: root.ink
                text: root.weather?.description ?? ""
            }

            Txt {
                width: parent.width
                horizontalAlignment: Text.AlignRight
                color: root.soft
                text: root.days[0] ? root.w.tr("H %1  L %2").arg(root.bare(root.days[0].maxTemp)).arg(root.bare(root.days[0].minTemp)) : ""
            }
        }
    }

    Txt {
        y: 62
        width: parent.width
        visible: root.known && root.w.small
        color: root.soft
        text: root.w.tr("Feels like %1").arg(root.weather?.feelsLike ?? "") + "  ·  " + root.w.tr("Humidity %1 %").arg(root.weather?.humidity ?? 0)
    }

    Rectangle {
        id: hourly

        y: 66
        width: parent.width
        height: 96
        radius: root.w.look.tileRadius
        color: root.plate
        visible: root.known && !root.w.small && root.hours.length > 0

        Row {
            anchors.fill: parent

            Repeater {
                model: root.hours

                delegate: Column {
                    id: hourOf

                    required property var modelData

                    width: hourly.width / 5
                    topPadding: 8
                    spacing: 3

                    Txt {
                        anchors.horizontalCenter: parent.horizontalCenter
                        color: root.soft
                        text: `${hourOf.modelData.hour}:00`
                    }
                    Sky {
                        anchors.horizontalCenter: parent.horizontalCenter
                        size: 22
                        name: hourOf.modelData.icon
                        night: hourOf.modelData.hour < 7 || hourOf.modelData.hour >= 20
                        color: root.ink
                    }
                    Txt {
                        anchors.horizontalCenter: parent.horizontalCenter
                        strong: true
                        color: root.ink
                        text: root.bare(hourOf.modelData.temp)
                    }
                    Txt {
                        anchors.horizontalCenter: parent.horizontalCenter
                        color: root.soft
                        font.pixelSize: 10
                        text: `${hourOf.modelData.rain} %`
                    }
                }
            }
        }
    }

    // Medium: days beside each other. Large: a line each
    Row {
        y: hourly.visible ? 172 : 72
        width: parent.width
        visible: root.known && !root.w.small && !root.w.large

        Repeater {
            model: root.days.slice(0, 5)

            delegate: Column {
                id: day

                required property var modelData
                required property int index

                width: root.width / 5
                spacing: 2

                Txt {
                    anchors.horizontalCenter: parent.horizontalCenter
                    color: root.soft
                    text: root.dayName(day.modelData.date, day.index)
                }
                Sky {
                    anchors.horizontalCenter: parent.horizontalCenter
                    size: 22
                    name: day.modelData.icon
                    color: root.ink
                }
                Txt {
                    anchors.horizontalCenter: parent.horizontalCenter
                    strong: true
                    color: root.ink
                    text: root.bare(day.modelData.maxTemp)
                }
                Txt {
                    anchors.horizontalCenter: parent.horizontalCenter
                    color: root.soft
                    text: root.bare(day.modelData.minTemp)
                }
            }
        }
    }

    Column {
        y: hourly.visible ? 174 : 72
        width: parent.width
        visible: root.known && root.w.large

        Repeater {
            model: root.days

            delegate: Item {
                id: line

                required property var modelData
                required property int index

                width: root.width
                height: 28

                Txt {
                    height: parent.height
                    color: root.ink
                    text: root.dayName(line.modelData.date, line.index)
                }
                Sky {
                    x: 120
                    anchors.verticalCenter: parent.verticalCenter
                    size: 22
                    name: line.modelData.icon
                    color: root.ink
                }
                Txt {
                    x: parent.width - 90
                    width: 40
                    height: parent.height
                    horizontalAlignment: Text.AlignRight
                    strong: true
                    color: root.ink
                    text: root.bare(line.modelData.maxTemp)
                }
                Txt {
                    x: parent.width - 40
                    width: 40
                    height: parent.height
                    horizontalAlignment: Text.AlignRight
                    color: root.soft
                    text: root.bare(line.modelData.minTemp)
                }
            }
        }
    }

    Txt {
        anchors.bottom: parent.bottom
        width: parent.width
        horizontalAlignment: Text.AlignHCenter
        visible: root.known && root.w.large
        color: root.soft
        text: `${root.w.tr("Sunrise")} ${root.weather?.sunrise ?? ""}  ·  ${root.w.tr("Sunset")} ${root.weather?.sunset ?? ""}  ·  ${root.w.tr("Wind %1 km/h").arg(Math.round(root.weather?.windSpeed ?? 0))}`
    }

    Empty {
        visible: !root.known
        icon: "cloud_off"
        text: root.weather?.off ? root.w.tr("The weather is asked for only when you want it") : root.w.tr("Weather unavailable")
        button: root.weather?.off ? root.w.tr("Show the weather") : root.w.tr("Try again")
        onClicked: root.weather?.show()
    }
}
