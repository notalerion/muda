// SPDX-License-Identifier: GPL-3.0-or-later
// From: upstream/glyph-rice/config/quickshell/glyph/home/Home.qml
pragma ComponentBehavior: Bound

import QtQuick
import "../kit"
import "../kit/dot" as Dot

Dot.Plate {
    id: root

    property var w
    readonly property color ink: root.w.look.fg

    Now {
        id: now

        live: root.w.live
    }

    Column {
        x: 24
        y: 24
        width: parent.width - 48

        Dot.Lb {
            w: root.w
            width: parent.width
            elide: Text.ElideRight
            text: root.w.locale.standaloneMonthName(now.date.getMonth())
        }
        Dot.Num {
            topPadding: lead + 8
            text: now.date.getDate()
            font.pixelSize: 118
        }
        Row {
            width: parent.width
            topPadding: 14

            Repeater {
                model: 7

                Dot.Lb {
                    id: day

                    required property int index
                    readonly property int weekday: (root.w.locale.firstDayOfWeek + day.index) % 7
                    readonly property bool today: now.date.getDay() === day.weekday

                    w: root.w
                    px: 11
                    font.letterSpacing: 0
                    width: parent.width / 7
                    horizontalAlignment: Text.AlignHCenter
                    text: root.w.locale.standaloneDayName(day.weekday, Locale.NarrowFormat)
                    color: day.today ? Dot.Face.fg : Dot.Face.grey

                    Rectangle {
                        visible: day.today
                        anchors { bottom: parent.bottom; horizontalCenter: parent.horizontalCenter }
                        width: 10
                        height: 2
                        color: Dot.Face.fg
                    }
                }
            }
        }
    }
}
