// SPDX-License-Identifier: GPL-3.0-or-later
// From: upstream/glyph-rice/config/quickshell/glyph/cal/Cal.qml
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import qs.pieces
import "../../../styles/nothing"
import "../../../styles/nothing/glyph"

ViewPanel {
    id: root

    property int minutes: 25

    readonly property var service: root.services.notifications ?? null
    readonly property var notes: root.visible ? Array.from(root.service?.list ?? []) : []
    readonly property bool focusing: (root.service?.focusUntil ?? 0) > 0
    readonly property real rest: root.focusing ? Math.max(0, root.service.focusUntil - second.date.getTime()) : root.minutes * 60000

    readonly property var speech: Qt.locale(String(root.services.i18n?.locale || "en_US"))

    function toggleFocus(): void {
        if (root.focusing)
            root.service.endFocus();
        else
            root.service?.startFocus(root.minutes);
    }

    function clockOf(ms: real): string {
        const s = Math.ceil(ms / 1000);
        return `${String(Math.floor(s / 60)).padStart(2, "0")}:${String(s % 60).padStart(2, "0")}`;
    }

    shade: Theme.bg
    shadeStrength: 0.35
    firstFocus: stage
    onOpening: {
        month.shift = 0;
        dayPage.rest();
    }
    onVisibleChanged: body.contentY = 0

    Month {
        id: month

        now: root.services.clock?.date ?? new Date()
        locale: root.speech
    }

    Planned {
        id: planned

        calendar: dayPage.calendar
        from: month.days[0].key
        to: month.days[41].key
        live: root.open
    }

    OtherPlaces {
        id: places

        services: root.services
        now: root.services.clock?.date ?? new Date()
        live: root.open
    }

    SystemClock {
        id: second

        enabled: root.visible && root.focusing
        precision: SystemClock.Seconds
    }

    PanelStage {
        id: stage

        readonly property bool low: stage.height < 840

        view: root
        scrolls: body
        Keys.onPressed: event => {
            const key = event.key;
            if (key === Qt.Key_Escape)
                root.close();
            else if (key === Qt.Key_Left || key === Qt.Key_PageUp)
                month.shift--;
            else if (key === Qt.Key_Right || key === Qt.Key_PageDown)
                month.shift++;
            else if (key === Qt.Key_Home)
                month.shift = 0;
            else if (key === Qt.Key_Space)
                root.toggleFocus();
            else
                return;
            event.accepted = true;
        }

        Plate {
            id: panel

            readonly property real off: 92 - 24 * (1 - root.t)
            readonly property bool onTop: Theme.barAt === "top"

            x: panel.onTop ? (stage.width - width) / 2 : Math.min(panel.off, stage.width - width - 14)
            y: panel.onTop ? panel.off : (stage.height - height) / 2
            width: Math.min(440, stage.width - 28)
            height: Math.min(col.height + 52, stage.height - (panel.onTop ? 106 : 28))
            opacity: root.motion.fade
            radius: Theme.corner(36)

            Flickable {
                id: body

                x: 20
                y: 26
                width: parent.width - 40
                height: parent.height - 52
                contentWidth: width
                contentHeight: col.height
                clip: contentHeight > height + 1
                interactive: clip
                boundsBehavior: Flickable.StopAtBounds

                Column {
                    id: col

                    x: 6
                    width: parent.width - 12
                    spacing: stage.low ? 14 : 18

                    Item {
                        width: parent.width
                        height: 44

                        Item {
                            width: named.width
                            height: parent.height

                            Row {
                                id: named

                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 12

                                Num {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: root.speech.standaloneMonthName(month.month, Locale.ShortFormat).replace(".", "")
                                    font { pixelSize: 44; capitalization: Font.Capitalize }
                                }

                                Column {
                                    anchors { verticalCenter: parent.verticalCenter; verticalCenterOffset: 7 }
                                    spacing: 2

                                    Lb { text: month.year }
                                    Lb { text: String(month.month + 1).padStart(2, "0"); px: 10 }
                                }
                            }

                            Tap {
                                enabled: month.shift !== 0
                                radius: 12
                                onTapped: month.shift = 0
                            }
                        }

                        Row {
                            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                            spacing: 10

                            RoundButton { icon: "\u{F0141}"; onTapped: month.shift-- }
                            RoundButton { icon: "\u{F0142}"; onTapped: month.shift++ }
                        }
                    }

                    Item {
                        width: parent.width
                        height: days.height

                        Grid {
                            id: days

                            width: parent.width
                            opacity: dayPage.shown ? 0 : 1
                            enabled: !dayPage.shown
                            columns: 7

                            Repeater {
                                model: 7

                                Text {
                                    required property int index

                                    width: col.width / 7
                                    height: 28
                                    horizontalAlignment: Text.AlignHCenter
                                    textFormat: Text.PlainText
                                    text: root.speech.standaloneDayName((month.first + index) % 7, Locale.NarrowFormat).toUpperCase()
                                    font { family: Theme.mono; pixelSize: 11 }
                                    color: Theme.grey
                                }
                            }

                            Repeater {
                                model: 42

                                Item {
                                    id: day

                                    required property int index
                                    readonly property var at: month.days[day.index]

                                    width: col.width / 7
                                    height: stage.low ? 30 : 46

                                    Rectangle {
                                        anchors.centerIn: parent
                                        visible: day.at.now
                                        width: Math.min(38, parent.height)
                                        height: width
                                        radius: width / 2
                                        color: Theme.fg
                                    }

                                    Text {
                                        anchors.centerIn: parent
                                        text: day.at.day
                                        font { family: Theme.mono; pixelSize: 14 }
                                        color: day.at.now ? Theme.ink : !day.at.own ? Theme.mute : day.at.weekday % 6 === 0 ? Theme.grey : Theme.fg
                                    }

                                    Rectangle {
                                        anchors { horizontalCenter: parent.horizontalCenter; verticalCenter: parent.verticalCenter; verticalCenterOffset: 12 }
                                        visible: planned.marked.has(day.at.key)
                                        width: 4
                                        height: 4
                                        radius: 2
                                        color: Theme.accent
                                    }

                                    Tap {
                                        enabled: dayPage.can
                                        activeFocusOnTab: day.at.now
                                        anchors.margins: stage.low ? 0 : 4
                                        onTapped: dayPage.show(day.at.key)
                                    }
                                }
                            }
                        }

                        DayPage {
                            id: dayPage

                            anchors.fill: parent
                            services: root.services
                            live: root.open
                        }
                    }

                    Column {
                        width: parent.width
                        visible: places.zones.length > 0
                        spacing: 8

                        Repeater {
                            model: places.zones

                            Item {
                                id: place

                                required property string modelData
                                readonly property var there: places.at(place.modelData)

                                width: col.width
                                height: 20

                                Lb {
                                    anchors { left: parent.left; right: day.left; rightMargin: 12; verticalCenter: parent.verticalCenter }
                                    elide: Text.ElideRight
                                    text: place.there.name
                                }

                                Lb {
                                    id: day

                                    anchors { right: time.left; rightMargin: text === "" ? 0 : 12; verticalCenter: parent.verticalCenter }
                                    text: place.there.day
                                    px: 10
                                }

                                Text {
                                    id: time

                                    anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                                    textFormat: Text.PlainText
                                    text: place.there.time
                                    font { family: Theme.mono; pixelSize: 14 }
                                    color: Theme.fg
                                }
                            }
                        }
                    }

                    Rectangle {
                        width: parent.width
                        height: 1
                        color: Theme.rim("panels")
                    }

                    Row {
                        spacing: 24

                        Item {
                            width: stage.low ? 120 : 164
                            height: width

                            Ring {
                                anchors.fill: parent
                                n: 44
                                dot: 5
                                f: root.focusing ? 1 - root.rest / Math.max(root.rest, root.minutes * 60000) : 0
                            }

                            Column {
                                anchors.centerIn: parent

                                Num {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: root.clockOf(root.rest)
                                    font.pixelSize: (text.length > 5 ? 32 : 38) - (stage.low ? 10 : 0)
                                }

                                Lb {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    topPadding: 10
                                    text: root.service?.onBreak ? root.tr("break") : root.focusing ? root.tr("focus") : root.tr("ready")
                                    color: root.focusing ? Theme.fg : Theme.grey
                                    px: 10
                                }
                            }
                        }

                        Column {
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: stage.low ? 8 : 16

                            Lb {
                                text: `${root.tr("focus")} · ${root.tr("min")}`
                            }

                            Row {
                                spacing: 8

                                Repeater {
                                    model: [15, 25, 45, 60]

                                    Rectangle {
                                        id: chip

                                        required property int modelData
                                        readonly property bool on: root.minutes === chip.modelData

                                        width: 44
                                        height: 44
                                        radius: 22
                                        color: chip.on ? Theme.fg : Theme.tile("panels")

                                        Text {
                                            anchors.centerIn: parent
                                            text: chip.modelData
                                            font { family: Theme.mono; pixelSize: 13 }
                                            color: chip.on ? Theme.ink : Theme.fg
                                        }

                                        Tap {
                                            onTapped: {
                                                root.minutes = chip.modelData;
                                                if (root.focusing)
                                                    root.service.startFocus(chip.modelData);
                                            }
                                        }
                                    }
                                }
                            }

                            Rectangle {
                                width: 200
                                height: 44
                                radius: Theme.corner(22)
                                color: root.focusing ? Theme.tile("panels") : Theme.fg

                                Row {
                                    anchors.centerIn: parent
                                    spacing: 8

                                    Icon {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: root.focusing ? "\u{F04DB}" : "\u{F040A}"
                                        color: root.focusing ? Theme.fg : Theme.ink
                                    }

                                    Lb {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: root.focusing ? root.tr("stop") : root.tr("start")
                                        color: root.focusing ? Theme.fg : Theme.ink
                                    }
                                }

                                Tap {
                                    onTapped: root.toggleFocus()
                                }
                            }
                        }
                    }

                    Rectangle {
                        width: parent.width
                        height: 1
                        visible: root.notes.length > 0
                        color: Theme.rim("panels")
                    }

                    Item {
                        width: parent.width
                        height: 20
                        visible: root.notes.length > 0

                        Lb {
                            text: `${root.tr("notifications")} · ${root.notes.length}`
                        }

                        Lb {
                            anchors.right: parent.right
                            text: root.tr("clear all")
                            color: Theme.fg

                            Tap {
                                anchors.margins: -5
                                radius: 8
                                onTapped: root.service.clearAll()
                            }
                        }
                    }

                    Column {
                        width: parent.width
                        visible: root.notes.length > 0
                        spacing: 10

                        Repeater {
                            model: KeyedRows {
                                objectProp: "id"
                                rows: root.notes.slice(0, 50)
                            }

                            NoteCard {
                                required property var modelData

                                note: modelData
                                width: col.width
                            }
                        }
                    }
                }
            }
        }
    }
}
