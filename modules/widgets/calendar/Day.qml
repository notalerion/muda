// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at the editor of Google Calendar (one line, the rest follows) and at alarms/Widget.qml
// One day: what is planned, and the small form for an entry. The calendars of every style load it (services.calendar.page)
pragma ComponentBehavior: Bound

import QtQuick
import qs.pieces
import "../kit"

FocusScope {
    id: root

    required property var calendar
    required property var engine
    required property string day
    property bool live: true

    property bool writing: false
    property var entry: null
    property var chosen: ({})
    property string asking: ""
    property string trouble: ""
    property bool busy: false

    readonly property string today: Days.key(new Date())
    readonly property var said: root.writing && !root.entry ? root.calendar.understand(title.text, root.today) : ({ title: title.text.trim() })
    readonly property string date: root.chosen.date ?? root.said.date ?? root.entry?.at.slice(0, 10) ?? root.day
    readonly property string time: root.chosen.time ?? root.said.time ?? root.entry?.time ?? ""
    readonly property string repeat: root.chosen.repeat ?? root.said.repeat ?? root.entry?.repeat ?? ""
    readonly property var remind: "remind" in root.chosen ? root.chosen.remind : root.entry && (root.entry.time === "") === (root.time === "") ? root.entry.remind : root.time !== "" ? 15 : -540
    readonly property bool good: root.said.title !== "" && !root.busy && clock.good

    readonly property var repeats: [
        { value: "", text: root.tr("Never") }, { value: "daily", text: root.tr("Every day") }, { value: "weekly", text: root.tr("Every week") },
        { value: "monthly", text: root.tr("Every month") }, { value: "yearly", text: root.tr("Every year") }
    ]
    readonly property var reminders: [
        { value: null, text: root.tr("No reminder") },
        ...(root.time === "" ? [
            { value: -540, text: root.tr("At 9 on that day") }, { value: 360, text: root.tr("At 18 the day before") }
        ] : [
            { value: 0, text: root.tr("When it starts") }, { value: 5, text: root.tr("5 min before") }, { value: 15, text: root.tr("15 min before") },
            { value: 30, text: root.tr("30 min before") }, { value: 60, text: root.tr("1 h before") }, { value: 1440, text: root.tr("1 day before") }
        ])
    ]
    readonly property var questions: ({
            repeat: { text: root.tr("Repeat"), options: root.repeats, take: value => root.choose({ repeat: value }) },
            remind: { text: root.tr("Reminder"), options: root.reminders, take: value => root.choose({ remind: value }) },
            remove: { text: root.tr("Delete"), options: [{ value: true, text: root.tr("Only this day") }, { value: false, text: root.tr("Every time") }], take: value => root.remove(value) }
        })

    readonly property var half: root.writing && title.text.trim() !== "" ? { day: root.day, entry: root.entry, chosen: root.chosen, title: title.text } : null
    onHalfChanged: root.calendar.half = root.half

    signal closed()

    function tr(text: string): string {
        return root.engine.tr(text);
    }

    function dateOf(day: string): date {
        return new Date(`${day}T12:00`);
    }

    function dayFrom(day: string, by: int): string {
        const at = root.dateOf(day);
        return Days.key(new Date(at.getFullYear(), at.getMonth(), at.getDate() + by, 12));
    }

    function clockText(time: string): string {
        return time === "" ? "" : root.engine.services?.clock?.time(new Date(`${root.day}T${time}`)) ?? time;
    }

    function repeatText(): string {
        return root.repeats.find(r => r.value === root.repeat)?.text ?? root.tr("In its own way");
    }

    function remindText(): string {
        return root.reminders.find(r => r.value === root.remind)?.text ?? root.tr("%1 min before").arg(root.remind);
    }

    function choose(what: var): void {
        root.chosen = Object.assign({}, root.chosen, what);
        root.asking = "";
    }

    function write(entry: var): void {
        root.entry = entry;
        root.chosen = {};
        root.asking = "";
        root.trouble = "";
        root.writing = true;
        title.text = entry?.title ?? "";
        clock.text = root.time;
        title.input.forceActiveFocus();
    }

    function goOn(half: var): void {
        root.write(half.entry);
        title.text = half.title;
        root.chosen = half.chosen;
    }

    function leave(): void {
        root.writing = false;
        root.asking = "";
        root.trouble = "";
        root.forceActiveFocus();
    }

    function back(): void {
        if (root.asking !== "")
            root.asking = "";
        else if (root.writing)
            root.leave();
        else
            root.closed();
    }

    function changes(): var {
        const now = { title: root.said.title, date: root.date, time: root.time, repeat: root.repeat, remind: root.remind };
        if (!root.entry)
            return Object.assign(now, root.said.minutes && root.time === root.said.time ? { minutes: root.said.minutes } : {});
        const was = Object.assign({}, root.entry, { date: root.entry.at.slice(0, 10), title: root.entry.title.trim() });
        return Object.keys(now).filter(key => now[key] !== was[key]).reduce((all, key) => Object.assign(all, { [key]: now[key] }), {});
    }

    function save(): void {
        if (!root.good)
            return;
        const changes = root.changes();
        if (Object.keys(changes).length === 0) {
            root.leave();
            return;
        }
        const day = root.date;
        root.busy = true;
        root.calendar.write(root.entry ? Object.assign(changes, { uid: root.entry.uid, rid: root.entry.rid, at: root.entry.at }) : changes, said => root?.done(said, day));
    }

    function remove(onlyThisDay: bool): void {
        root.busy = true;
        root.calendar.remove(root.entry, onlyThisDay, said => root?.done(said, root.day));
    }

    function done(said: var, day: string): void {
        root.busy = false;
        root.asking = "";
        if (!said.ok) {
            root.trouble = root.tr(said.error);
            return;
        }
        root.day = day;
        root.leave();
    }

    onTimeChanged: {
        if (!clock.input.activeFocus)
            clock.text = root.time;
    }
    Component.onCompleted: root.forceActiveFocus()
    Keys.onPressed: event => {
        const step = ({ [Qt.Key_Left]: -1, [Qt.Key_Right]: 1 })[event.key];
        if (event.key === Qt.Key_Escape)
            root.back();
        else if (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab)
            return;
        else if (!root.writing && step)
            root.day = root.dayFrom(root.day, step);
        else if (!root.writing && [Qt.Key_Return, Qt.Key_Enter].includes(event.key))
            root.write(null);
        event.accepted = true;
    }

    Planned {
        id: planned

        calendar: root.calendar
        from: root.day
        to: root.day
        live: root.live
    }

    component Press: Btn {
        id: press

        activeFocusOnTab: press.visible && press.enabled
        Keys.onPressed: event => {
            if (![Qt.Key_Return, Qt.Key_Enter, Qt.Key_Space].includes(event.key))
                return;
            press.clicked();
            event.accepted = true;
        }

        Rectangle {
            anchors.fill: parent
            anchors.margins: -2
            visible: press.activeFocus
            radius: press.radius + 2
            color: "transparent"
            border.width: 2
            border.color: Kit.look.fg
        }
    }

    MouseArea {
        anchors.fill: parent
        onWheel: wheel => wheel.accepted = true
    }

    Item {
        id: head

        width: parent.width
        height: 32

        Press {
            id: leaving

            anchors.verticalCenter: parent.verticalCenter
            icon: "arrow_back"
            hint: root.tr("Back")
            onClicked: root.back()
        }

        Txt {
            anchors { left: leaving.right; leftMargin: 6; right: steps.left; top: parent.top; bottom: parent.bottom }
            title: true
            text: root.asking !== "" ? root.questions[root.asking].text : root.writing ? root.entry ? root.tr("Change entry") : root.tr("New entry") : root.engine.longDate(root.dateOf(root.day))
        }

        Row {
            id: steps

            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
            visible: !root.writing

            Press {
                icon: "chevron_left"
                hint: root.tr("Previous day")
                onClicked: root.day = root.dayFrom(root.day, -1)
            }
            Press {
                icon: "chevron_right"
                hint: root.tr("Next day")
                onClicked: root.day = root.dayFrom(root.day, 1)
            }
        }
    }

    Item {
        anchors { fill: parent; topMargin: head.height + 6 }
        visible: !root.writing

        Rows {
            id: list

            anchors { fill: parent; bottomMargin: 36 }
            model: planned.on(root.day)

            delegate: Tile {
                id: line

                required property var modelData

                width: ListView.view.width
                height: line.modelData.fixed ? 44 : 34
                button: !line.modelData.fixed
                activeFocusOnTab: line.button
                border { width: line.activeFocus ? 2 : 0; color: Kit.look.fg }
                Accessible.role: line.button ? Accessible.Button : Accessible.StaticText
                Accessible.name: words.text
                Keys.onReturnPressed: line.clicked()
                Keys.onSpacePressed: line.clicked()
                onClicked: {
                    if (line.button)
                        root.write(line.modelData);
                }

                Rectangle {
                    x: 8
                    y: 9
                    width: 3
                    height: 16
                    radius: 1.5
                    color: line.modelData.fixed ? Kit.look.sub : Kit.look.accent
                }

                Txt {
                    id: words

                    x: 18
                    width: parent.width - 26
                    height: 34
                    text: [[line.modelData.time, line.modelData.until].filter(Boolean).map(root.clockText).join(" – "), line.modelData.title].filter(Boolean).join("  ")
                }

                Txt {
                    x: 18
                    y: 25
                    width: parent.width - 26
                    visible: line.modelData.fixed
                    sub: true
                    font.pixelSize: 10
                    text: root.tr("Only to read, it cannot be changed here")
                }
            }

            Txt {
                anchors.centerIn: parent
                width: Math.min(implicitWidth, parent.width)
                visible: list.count === 0
                sub: true
                text: planned.trouble !== "" ? root.tr(planned.trouble) : root.tr("Nothing planned")
            }
        }

        Row {
            id: foot

            anchors.bottom: parent.bottom
            spacing: 8

            Press {
                id: adding

                main: true
                icon: "add"
                text: root.tr("New entry")
                onClicked: root.write(null)
            }
            Press {
                visible: Boolean(root.calendar.last?.words)
                text: root.tr("Undo")
                hint: root.calendar.last?.words ?? ""
                onClicked: root.calendar.undo(said => {
                    if (root && !said.ok)
                        root.trouble = root.tr(said.error);
                })
            }
            Txt {
                width: Math.min(implicitWidth, Math.max(0, foot.parent.width - x))
                height: adding.height
                elide: Text.ElideRight
                sub: true
                text: root.trouble || (root.calendar.last?.words ?? "")
            }
        }
    }

    Flickable {
        anchors { fill: parent; topMargin: head.height + 6 }
        visible: root.writing
        contentHeight: form.height + 4
        clip: contentHeight > height
        interactive: clip
        boundsBehavior: Flickable.StopAtBounds

        Flow {
            width: parent.width
            visible: root.asking !== ""
            spacing: 6
            padding: 2

            Repeater {
                model: root.questions[root.asking]?.options ?? []

                delegate: Press {
                    id: option

                    required property var modelData

                    text: option.modelData.text
                    on: root.asking !== "remove" && option.modelData.value === root[root.asking]
                    onClicked: root.questions[root.asking].take(option.modelData.value)
                }
            }
        }

        Column {
            id: form

            x: 2
            width: parent.width - 4
            visible: root.asking === ""
            spacing: 8

            Field {
                id: title

                width: parent.width
                hint: root.tr("Dentist friday 10:30")
                onAccepted: root.save()
            }

            Flow {
                width: parent.width
                spacing: 6

                Row {
                    Press {
                        icon: "chevron_left"
                        hint: root.tr("Previous day")
                        onClicked: root.choose({ date: root.dayFrom(root.date, -1) })
                    }
                    Txt {
                        width: 88
                        height: 28
                        horizontalAlignment: Text.AlignHCenter
                        text: root.engine.locale.toString(root.dateOf(root.date), "ddd d MMM")
                    }
                    Press {
                        icon: "chevron_right"
                        hint: root.tr("Next day")
                        onClicked: root.choose({ date: root.dayFrom(root.date, 1) })
                    }
                }

                Field {
                    id: clock

                    readonly property string typed: clock.text.trim()
                    readonly property string meant: /^\d{1,2}$/.test(clock.typed) ? root.calendar.understand(`x ${clock.typed}:00`, root.today).time ?? "" : root.calendar.understand(`x ${clock.typed}`, root.today).time ?? ""
                    readonly property bool good: clock.typed === "" || clock.meant !== ""

                    width: 72
                    height: 28
                    hint: root.tr("Time")
                    border.color: !clock.good ? Kit.look.bad : clock.input.activeFocus ? Kit.look.accent : Kit.look.line
                    onAccepted: root.save()

                    Connections {
                        target: clock.input

                        function onTextEdited(): void {
                            if (clock.good)
                                root.choose({ time: clock.meant });
                        }
                    }
                }

                Press {
                    text: root.tr("Whole day")
                    on: clock.typed === ""
                    onClicked: {
                        clock.text = "";
                        root.choose({ time: "" });
                    }
                }

                Press {
                    visible: root.repeat !== "one"
                    icon: "refresh"
                    text: root.repeatText()
                    hint: root.tr("Repeat")
                    onClicked: root.asking = "repeat"
                }

                Press {
                    icon: "notifications"
                    text: root.remindText()
                    hint: root.tr("Reminder")
                    onClicked: root.asking = "remind"
                }
            }

            Txt {
                width: parent.width
                visible: text !== ""
                wrapMode: Text.Wrap
                sub: root.trouble === ""
                color: root.trouble !== "" ? Kit.look.bad : Kit.look.sub
                text: root.trouble || (root.entry && !["", "one"].includes(root.entry.repeat) ? root.tr("A change counts for every time") : "")
            }

            Row {
                spacing: 6

                Press {
                    main: true
                    enabled: root.good
                    text: root.tr("Save")
                    onClicked: root.save()
                }
                Press {
                    visible: root.entry !== null
                    enabled: !root.busy
                    text: root.tr("Delete")
                    onClicked: {
                        if (root.entry.repeat === "" || root.entry.repeat === "one")
                            root.remove(root.entry.repeat === "one");
                        else
                            root.asking = "remove";
                    }
                }
                Press {
                    text: root.tr("Cancel")
                    onClicked: root.leave()
                }
            }
        }
    }
}
