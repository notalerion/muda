// SPDX-License-Identifier: GPL-3.0-or-later
// The month and the entries of services.calendar; those of an .ics file or address are only read. The form is Day.qml
pragma ComponentBehavior: Bound

import QtQuick
import qs.pieces
import "../kit"

Item {
    id: root

    property var w
    readonly property string today: month.today
    property string day: root.today
    readonly property var calendar: root.w.services?.calendar ?? null
    readonly property var plans: root.w.small ? planned.all.filter(e => e.date >= root.today).sort((a, b) => (a.date + a.time).localeCompare(b.date + b.time)) : planned.on(root.day)
    readonly property string heading: root.w.small || page.shown ? "" : root.w.locale.toString(month.start, "MMMM yyyy")

    Planned {
        id: planned

        readonly property date ahead: new Date(month.now.getFullYear(), month.now.getMonth(), month.now.getDate() + 60, 12)

        calendar: root.calendar
        from: root.w.small ? root.today : month.days[0].key
        to: root.w.small ? Days.key(planned.ahead) : month.days[41].key
        live: root.w.live
    }

    DayPage {
        id: page

        z: 1
        anchors.fill: parent
        services: root.w.services
        live: root.w.live
    }

    Now {
        id: clock

        live: root.w.live
    }

    Month {
        id: month

        now: clock.date
        locale: root.w.locale
        first: root.w.settings.monday === "" ? Qt.locale().firstDayOfWeek % 7 : Number(root.w.settings.monday)
    }

    Item {
        visible: !root.w.small && !page.shown
        width: parent.width
        height: 218

        Row {
            anchors.right: parent.right
            y: -34
            anchors.rightMargin: 26

            Btn {
                icon: "chevron_left"
                onClicked: month.shift--
            }
            Btn {
                icon: "chevron_right"
                onClicked: month.shift++
            }
        }

        Grid {
            columns: 7

            Repeater {
                model: 7

                delegate: Txt {
                    required property int index

                    width: root.width / 7
                    height: 24
                    horizontalAlignment: Text.AlignHCenter
                    sub: true
                    text: root.w.locale.dayName((index + month.first) % 7, Locale.ShortFormat).slice(0, 2)
                }
            }

            Repeater {
                model: 42

                delegate: Item {
                    id: cell

                    required property int index
                    readonly property var at: month.days[cell.index]

                    width: root.width / 7
                    height: 32

                    Rectangle {
                        anchors.centerIn: parent
                        width: 28
                        height: 28
                        radius: 14
                        color: cell.at.now ? root.w.look.accent : over.containsMouse ? root.w.look.hover : "transparent"
                        border.width: cell.at.key === root.day ? 1 : 0
                        border.color: root.w.look.accent
                    }

                    Txt {
                        anchors.centerIn: parent
                        text: cell.at.day
                        strong: cell.at.now
                        color: cell.at.now ? root.w.look.accentInk : root.w.look.fg
                        opacity: cell.at.own ? 1 : 0.4
                    }

                    Rectangle {
                        visible: planned.marked.has(cell.at.key)
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: 25
                        width: 4
                        height: 4
                        radius: 2
                        color: cell.at.now ? root.w.look.accentInk : root.w.look.accent
                    }

                    MouseArea {
                        id: over

                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: root.day = cell.at.key
                        onDoubleClicked: page.write(root.day, null)
                    }
                }
            }
        }
    }

    // The day that is chosen. In the medium size there is a line for it
    Item {
        visible: !page.shown
        anchors.fill: parent
        anchors.topMargin: root.w.small ? 0 : 222

        Item {
            id: line

            width: parent.width
            height: 26

            Txt {
                width: parent.width - 34
                height: parent.height
                strong: true
                text: {
                    if (planned.trouble !== "")
                        return root.w.tr(planned.trouble);
                    if (root.w.size === "medium" && root.plans.length > 0)
                        return root.plans.map(e => `${e.time} ${e.title}`.trim()).join("  ·  ");
                    return root.w.locale.toString(new Date(root.day.replace(/-/g, "/")), root.w.locale.name === "en_US" ? "dddd, MMMM d" : "dddd, d MMMM");
                }
            }

            Btn {
                anchors.right: parent.right
                height: parent.height
                visible: page.can && !root.w.trial
                icon: "add"
                hint: root.w.tr("New entry")
                onClicked: page.write(root.day, null)
            }
        }

        Rows {
            visible: root.w.size !== "medium"
            anchors.fill: parent
            anchors.topMargin: 32
            model: root.plans

            delegate: Tile {
                id: event

                required property var modelData

                width: ListView.view.width
                height: 30
                button: !event.modelData.fixed && !root.w.trial
                onClicked: page.write(event.modelData.date, event.modelData)

                Rectangle {
                    x: 8
                    anchors.verticalCenter: parent.verticalCenter
                    width: 3
                    height: 16
                    radius: 1.5
                    color: event.modelData.fixed ? root.w.look.sub : root.w.look.accent
                }

                Txt {
                    x: 18
                    width: parent.width - 26
                    height: parent.height
                    text: [root.w.small && event.modelData.date !== root.today ? root.w.locale.toString(new Date(event.modelData.date.replace(/-/g, "/")), "d MMM") : "", event.modelData.time, event.modelData.title].filter(Boolean).join("  ")
                }
            }

            Txt {
                anchors.centerIn: parent
                visible: root.plans.length === 0
                sub: true
                text: root.w.tr("Nothing planned")
            }
        }
    }
}
