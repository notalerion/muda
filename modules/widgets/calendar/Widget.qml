// SPDX-License-Identifier: GPL-3.0-or-later
// Own events are kept with the widgets; those of an .ics file or address are only read. Own events with a time are told when they start (engine/Alarms.qml).
pragma ComponentBehavior: Bound

import QtQuick
import "../kit"

Item {
    id: root

    property var w
    readonly property string today: root.name(root.w.live ? new Date() : new Date())
    property string day: root.today
    property date shown: new Date()
    readonly property int first: root.w.settings.monday === "" ? root.w.locale.firstDayOfWeek % 7 : Number(root.w.settings.monday)
    readonly property var own: root.w.store.events ?? []
    property var others: []
    readonly property string source: root.w.settings.source ?? ""
    property string trouble: ""
    readonly property var marked: new Set([...root.own, ...root.others].map(e => e.date))
    readonly property var plans: [...root.own, ...root.others].filter(e => root.w.small ? e.date >= root.today : e.date === root.day).sort((a, b) => (a.date + a.time).localeCompare(b.date + b.time))
    readonly property string heading: root.w.small ? "" : root.w.locale.toString(root.shown, "MMMM yyyy")
    property bool writing: false

    function name(d: date): string {
        return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, "0")}-${String(d.getDate()).padStart(2, "0")}`;
    }

    function turn(by: int): void {
        root.shown = by === 0 ? new Date() : new Date(root.shown.getFullYear(), root.shown.getMonth() + by, 1);
        root.read();
    }

    function read(): void {
        root.trouble = "";
        if (root.source === "")
            root.others = [];
        else if (root.w.live)
            root.w.ask(["ics", root.source, root.name(new Date(root.shown.getFullYear(), root.shown.getMonth() - 1, 20)), root.name(new Date(root.shown.getFullYear(), root.shown.getMonth() + 2, 10))], 900, said => {
                root.trouble = said.ok ? "" : said.error;
                root.others = said.events ?? [];
            });
    }

    // "14:30 Dentist": the time is what stands in front
    function add(text: string): void {
        const found = text.trim().match(/^(?:(\d{1,2})[:.](\d{2})\s+)?(.+)$/);
        root.writing = false;
        if (!found || Number(found[1] ?? 0) > 23 || Number(found[2] ?? 0) > 59)
            return;
        root.w.save({ events: [...root.own, { id: Date.now().toString(36), date: root.day, time: found[1] ? `${found[1].padStart(2, "0")}:${found[2]}` : "", title: found[3] }] });
    }

    onSourceChanged: root.read()

    Connections {
        target: root.w

        function onLiveChanged(): void {
            if (root.w.live)
                root.read();
        }
    }

    Item {
        id: month

        visible: !root.w.small
        width: parent.width
        height: 218

        Row {
            anchors.right: parent.right
            y: -34
            anchors.rightMargin: 26

            Btn {
                icon: "chevron_left"
                onClicked: root.turn(-1)
            }
            Btn {
                icon: "chevron_right"
                onClicked: root.turn(1)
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
                    text: root.w.locale.dayName((index + root.first) % 7, Locale.ShortFormat).slice(0, 2)
                }
            }

            Repeater {
                model: 42

                delegate: Item {
                    id: cell

                    required property int index
                    readonly property date at: {
                        const y = root.shown.getFullYear(), m = root.shown.getMonth();
                        return new Date(y, m, 1 + cell.index - (new Date(y, m, 1).getDay() - root.first + 7) % 7);
                    }
                    readonly property string date: root.name(cell.at)
                    readonly property bool now: cell.date === root.today

                    width: root.width / 7
                    height: 32

                    Rectangle {
                        anchors.centerIn: parent
                        width: 28
                        height: 28
                        radius: 14
                        color: cell.now ? root.w.look.accent : over.containsMouse ? root.w.look.hover : "transparent"
                        border.width: cell.date === root.day ? 1 : 0
                        border.color: root.w.look.accent
                    }

                    Txt {
                        anchors.centerIn: parent
                        text: cell.at.getDate()
                        strong: cell.now
                        color: cell.now ? root.w.look.accentInk : root.w.look.fg
                        opacity: cell.at.getMonth() === root.shown.getMonth() ? 1 : 0.4
                    }

                    Rectangle {
                        visible: root.marked.has(cell.date)
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: 25
                        width: 4
                        height: 4
                        radius: 2
                        color: cell.now ? root.w.look.accentInk : root.w.look.accent
                    }

                    MouseArea {
                        id: over

                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: root.day = cell.date
                        onDoubleClicked: root.writing = true
                    }
                }
            }
        }
    }

    // The day that is chosen. In the medium size there is a line for it
    Item {
        anchors.fill: parent
        anchors.topMargin: root.w.small ? 0 : 222

        Item {
            id: line

            width: parent.width
            height: 26

            Txt {
                width: parent.width - 34
                height: parent.height
                visible: !root.writing
                strong: true
                text: {
                    if (root.trouble !== "")
                        return root.w.tr(root.trouble);
                    if (root.w.size === "medium" && root.plans.length > 0)
                        return root.plans.map(e => `${e.time} ${e.title}`.trim()).join("  ·  ");
                    return root.w.locale.toString(new Date(root.day.replace(/-/g, "/")), root.w.locale.name === "en_US" ? "dddd, MMMM d" : "dddd, d MMMM");
                }
            }

            Field {
                width: parent.width - 34
                height: parent.height
                visible: root.writing
                hint: root.w.tr("14:30 Dentist")
                onVisibleChanged: {
                    text = "";
                    if (visible)
                        input.forceActiveFocus();
                }
                onAccepted: text => root.add(text)
            }

            Btn {
                anchors.right: parent.right
                height: parent.height
                icon: root.writing ? "close" : "add"
                hint: root.w.tr("New event")
                onClicked: root.writing = !root.writing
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

                Rectangle {
                    x: 8
                    anchors.verticalCenter: parent.verticalCenter
                    width: 3
                    height: 16
                    radius: 1.5
                    color: root.w.look.accent
                }

                Txt {
                    x: 18
                    width: parent.width - 48
                    height: parent.height
                    text: [root.w.small && event.modelData.date !== root.today ? root.w.locale.toString(new Date(event.modelData.date.replace(/-/g, "/")), "d MMM") : "", event.modelData.time, event.modelData.title].filter(Boolean).join("  ")
                }

                Btn {
                    anchors.right: parent.right
                    visible: Boolean(event.modelData.id)
                    icon: "close"
                    iconSize: 12
                    onClicked: root.w.save({ events: root.own.filter(e => e.id !== event.modelData.id) })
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
