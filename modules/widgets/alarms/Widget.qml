// SPDX-License-Identifier: GPL-3.0-or-later
// The list of alarms; ringing is done by engine/Alarms.qml, also with the board closed
pragma ComponentBehavior: Bound

import QtQuick
import "../kit"

Item {
    id: root

    property var w
    readonly property var list: root.w.store.list ?? []
    readonly property var engine: root.w.engine.alarms
    // The one that is changed: { id, time, label, days, silent }
    property var edited: null
    readonly property int outputs: root.edited ? root.w.engine.services?.audio?.sinks.length ?? 0 : -1

    onOutputsChanged: {
        if (root.outputs >= 0)
            root.engine.askWhetherHeard();
    }

    function save(): void {
        const e = root.edited;
        const alarm = { id: e.id || Date.now().toString(36), time: e.time, label: words.text.trim(), days: e.days, silent: e.silent ?? false, on: true, snooze: 0 };
        root.w.save({ list: [...root.list.filter(a => a.id !== e.id), alarm].sort((a, b) => a.time.localeCompare(b.time)) });
        root.edited = null;
    }

    function edit(alarm: var): void {
        const next = new Date(Date.now() + 3600000);
        root.edited = alarm ?? { id: "", time: `${String(next.getHours()).padStart(2, "0")}:00`, label: "", days: [], silent: false };
        words.text = root.edited.label;
        root.engine.askOnce();
    }

    function turn(hours: int, minutes: int): void {
        const [h, m] = root.edited.time.split(":").map(Number);
        const all = ((h + hours) * 60 + m + minutes + 1440) % 1440;
        root.edited = Object.assign({}, root.edited, { time: `${String(Math.floor(all / 60)).padStart(2, "0")}:${String(all % 60).padStart(2, "0")}` });
    }

    function dateOf(time: string): date {
        const [h, m] = time.split(":").map(Number);
        return new Date(2000, 0, 1, h, m);
    }

    function halfOfDay(time: string): string {
        return root.w.twelve ? Qt.formatTime(root.dateOf(time), "AP") : "";
    }

    function daysText(alarm: var): string {
        const days = alarm.days ?? [];
        if (days.length === 0)
            return root.w.tr("Once");
        if (days.length === 7)
            return root.w.tr("Every day");
        return [1, 2, 3, 4, 5, 6, 0].filter(d => days.includes(d)).map(d => root.w.locale.dayName(d, Locale.ShortFormat)).join(" ");
    }

    function until(alarm: var): string {
        const at = root.engine.next(alarm, Date.now());
        const minutes = Math.ceil((at - Date.now()) / 60000);
        return at === 0 ? "" : minutes < 60 ? root.w.tr("in %1 min").arg(minutes) : root.w.tr("in %1 h %2 min").arg(Math.floor(minutes / 60)).arg(minutes % 60);
    }

    Btn {
        x: parent.width - 54
        y: -32
        visible: root.edited === null && !root.w.trial
        icon: "add"
        hint: root.w.tr("New alarm")
        onClicked: root.edit(null)
    }

    Rows {
        anchors.fill: parent
        visible: root.edited === null
        model: root.list

        delegate: Tile {
            id: line

            required property var modelData

            width: ListView.view.width
            height: root.w.small ? 38 : 54
            button: true
            onClicked: root.edit(line.modelData)

            Column {
                x: 12
                anchors.verticalCenter: parent.verticalCenter
                width: 66
                opacity: line.modelData.on ? 1 : 0.5

                Num {
                    width: parent.width
                    px: root.w.small ? 18 : 22
                    text: root.w.clockText(root.dateOf(line.modelData.time))
                }
                Txt {
                    visible: text !== ""
                    sub: true
                    font.pixelSize: 10
                    text: root.halfOfDay(line.modelData.time)
                }
            }

            Column {
                x: 84
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - x - 54

                Txt {
                    width: parent.width
                    strong: true
                    text: line.modelData.label || root.w.tr("Alarm")
                }
                Txt {
                    width: parent.width
                    sub: true
                    font.pixelSize: 11
                    text: [root.daysText(line.modelData), line.modelData.silent ? root.w.tr("Silent") : "", root.w.live && line.modelData.on ? root.until(line.modelData) : ""].filter(Boolean).join(", ")
                }
            }

            Toggle {
                anchors.right: parent.right
                anchors.rightMargin: 10
                anchors.verticalCenter: parent.verticalCenter
                on: line.modelData.on
                onClicked: root.engine.setAlarm(line.modelData.id, { on: !line.modelData.on, snooze: 0 })
            }
        }
    }

    Empty {
        visible: root.edited === null && root.list.length === 0
        icon: "alarm"
        text: root.w.tr("No alarms")
        button: root.w.trial ? "" : root.w.tr("New alarm")
        onClicked: root.edit(null)
    }

    Flickable {
        anchors.fill: parent
        visible: root.edited !== null
        contentHeight: form.height
        clip: true
        interactive: contentHeight > height

        Column {
            id: form

            width: parent.width
            spacing: 8

            Item {
                width: parent.width
                height: 40

                Row {
                    anchors.verticalCenter: parent.verticalCenter

                    Btn {
                        anchors.verticalCenter: parent.verticalCenter
                        icon: "remove"
                        onClicked: root.turn(-1, 0)
                    }
                    Num {
                        anchors.verticalCenter: parent.verticalCenter
                        px: 30
                        text: root.edited ? root.w.clockText(root.dateOf(root.edited.time)).split(":")[0] : ""

                        MouseArea {
                            anchors.fill: parent
                            onWheel: event => root.turn(event.angleDelta.y > 0 ? 1 : -1, 0)
                        }
                    }
                    Btn {
                        anchors.verticalCenter: parent.verticalCenter
                        icon: "add"
                        onClicked: root.turn(1, 0)
                    }
                }

                Row {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter

                    Btn {
                        anchors.verticalCenter: parent.verticalCenter
                        icon: "remove"
                        onClicked: root.turn(0, -5)
                    }
                    Num {
                        anchors.verticalCenter: parent.verticalCenter
                        px: 30
                        text: root.edited?.time.split(":")[1] ?? ""

                        MouseArea {
                            anchors.fill: parent
                            onWheel: event => root.turn(0, event.angleDelta.y > 0 ? 1 : -1)
                        }
                    }
                    Btn {
                        anchors.verticalCenter: parent.verticalCenter
                        icon: "add"
                        onClicked: root.turn(0, 5)
                    }
                }

                Num {
                    anchors.centerIn: parent
                    px: 30
                    text: ":"
                }
                Txt {
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.bottom
                    sub: true
                    font.pixelSize: 10
                    text: root.edited ? root.halfOfDay(root.edited.time) : ""
                }
            }

            Row {
                spacing: 4

                Repeater {
                    model: [1, 2, 3, 4, 5, 6, 0]

                    delegate: Btn {
                        required property int modelData

                        width: (form.width - 24) / 7
                        implicitHeight: 26
                        on: root.edited?.days.includes(modelData) ?? false
                        text: root.w.locale.dayName(modelData, Locale.NarrowFormat)
                        onClicked: root.edited = Object.assign({}, root.edited, { days: on ? root.edited.days.filter(d => d !== modelData) : [...root.edited.days, modelData] })
                    }
                }
            }

            Field {
                id: words

                width: parent.width
                hint: root.w.tr("Name")
                onAccepted: root.save()
            }

            Btn {
                icon: root.edited?.silent ? "volume_off" : "volume_up"
                text: root.edited?.silent ? root.w.tr("Silent") : root.w.tr("With sound")
                onClicked: root.edited = Object.assign({}, root.edited, { silent: !root.edited.silent })
            }

            Txt {
                visible: !root.edited?.silent && !(root.engine.heard && root.engine.aloud)
                width: parent.width
                sub: true
                font.pixelSize: 11
                wrapMode: Text.Wrap
                text: root.engine.heard ? root.w.tr("No loudspeaker: it rings only in the headphones") : root.w.tr("No sound output: it is only shown")
            }

            Txt {
                visible: !root.engine.wakes
                width: parent.width
                sub: true
                font.pixelSize: 11
                text: root.w.tr("Rings only while the computer is on")
            }

            Row {
                spacing: 6

                Btn {
                    main: true
                    text: root.w.tr("Save")
                    onClicked: root.save()
                }
                Btn {
                    text: root.w.tr("Cancel")
                    onClicked: root.edited = null
                }
                Btn {
                    visible: Boolean(root.edited?.id)
                    icon: "delete"
                    hint: root.w.tr("Delete")
                    onClicked: {
                        root.w.save({ list: root.list.filter(a => a.id !== root.edited.id) });
                        root.edited = null;
                    }
                }
            }
        }
    }
}
