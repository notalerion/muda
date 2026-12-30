// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import "../kit"

Item {
    id: root

    property var w
    readonly property var weather: root.w.services.weather

    function art(kind: string): string {
        return /thunder/.test(kind) ? "bolt" : /rain|drizzle|snow|hail|sleet/.test(kind) ? "cloud-rain" : /fog|mist/.test(kind) ? "cloud-fog" : /cloud/.test(kind) ? "cloud" : /night/.test(kind) ? "moon" : "sun";
    }

    component Art: Image {
        property string kind

        source: Qt.resolvedUrl(`../kit/pixel/${root.art(kind)}.svg`)
        sourceSize: Qt.size(width * root.w.unit, height * root.w.unit)
        smooth: false
    }

    Art {
        width: 24
        height: 24
        kind: root.weather?.icon ?? ""
    }
    Pix {
        x: 30
        y: 1
        w: root.w
        n: 2
        text: root.weather?.temp || "--"
    }
    Pix {
        x: 30
        y: 18
        w: root.w
        room: 86
        text: root.weather?.description ?? ""
    }
    Row {
        y: 31
        spacing: 4

        Repeater {
            model: (root.weather?.forecast ?? []).slice(1, 4)

            delegate: Item {
                id: day

                required property var modelData

                width: 36
                height: 21

                Art {
                    width: 12
                    height: 12
                    kind: day.modelData.icon
                }
                Pix {
                    x: 14
                    y: 3
                    w: root.w
                    text: parseInt(day.modelData.maxTemp) + "°"
                }
                Pix {
                    y: 14
                    w: root.w
                    tone: "#c8c8c8"
                    text: root.w.locale.toString(new Date(day.modelData.date.replace(/\//g, "-") + "T12:00"), "ddd")
                }
            }
        }
    }
}
