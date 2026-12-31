// SPDX-License-Identifier: GPL-3.0-or-later
// From: upstream/glyph-rice/config/quickshell/glyph/cal/Cal.qml
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import "../../../styles/nothing"
import "../../../styles/nothing/glyph"

// qmllint disable uncreatable-type
PanelWindow {
    // qmllint enable uncreatable-type
    id: root

    required property var tokens
    required property var services
    required property var bus
    property bool committed: false
    property bool open: false

    property int shift: 0
    property int minutes: 25

    readonly property bool surfaceReady: true
    readonly property bool mustMap: false
    readonly property string surfaceNamespace: WlrLayershell.namespace
    readonly property int reportedExclusiveZone: 0
    readonly property string screenNameKey: root.screen?.name ?? ""
    readonly property real t: motion.progress
    readonly property var service: root.services.notifications ?? null
    readonly property var notes: root.visible ? Array.from(root.service?.list ?? []) : []
    readonly property bool focusing: (root.service?.focusUntil ?? 0) > 0
    readonly property real rest: root.focusing ? Math.max(0, root.service.focusUntil - second.date.getTime()) : root.minutes * 60000

    readonly property var speech: Qt.locale(String(root.services.i18n?.locale || "en_US"))
    readonly property int firstDay: root.speech.firstDayOfWeek % 7
    readonly property date today: root.services.clock?.date ?? new Date()
    readonly property date month: new Date(root.today.getFullYear(), root.today.getMonth() + root.shift, 1)
    readonly property int lead: (root.month.getDay() - root.firstDay + 7) % 7

    function tr(text: string): string {
        return root.services.i18n?.tr(text) ?? text;
    }

    function close(): void {
        root.bus.close("notifications", root.screenNameKey);
    }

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

    function move(): void {
        Motion.services = root.services;
        if (root.open && root.committed)
            motion.open();
        else
            motion.close();
    }

    visible: root.committed && (root.open || motion.running)
    onOpenChanged: {
        if (root.open)
            root.shift = 0;
        root.move();
    }
    onCommittedChanged: root.move()
    onVisibleChanged: {
        body.contentY = 0;
        if (root.visible)
            stage.forceActiveFocus();
    }
    Component.onCompleted: root.move()

    color: "transparent"
    anchors { top: true; bottom: true; left: true; right: true }
    WlrLayershell.namespace: "muda-proto-notifications-nothing"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.exclusionMode: ExclusionMode.Ignore
    WlrLayershell.keyboardFocus: root.open && root.visible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    Skin {
        tokens: root.tokens
        services: root.services
    }

    PanelMotion {
        id: motion

        enterTime: Math.round(350 * Motion.factor)
        exitTime: Math.round(350 * Motion.factor)
    }

    SystemClock {
        id: second

        enabled: root.visible && root.focusing
        precision: SystemClock.Seconds
    }

    Connections {
        target: root.services.session ?? null

        function onLockedChanged(): void {
            if (root.services.session.locked && root.open)
                root.close();
        }
    }

    Rectangle {
        anchors.fill: parent
        color: Theme.bg
        opacity: 0.35 * motion.fade

        MouseArea {
            anchors.fill: parent
            onClicked: root.close()
        }
    }

    FocusScope {
        id: stage

        readonly property real s: Math.max(1, Theme.scaleOf(root.screen))
        readonly property bool low: stage.height < 840
        readonly property Item seen: root.activeFocusItem ?? null

        width: parent.width / stage.s
        height: parent.height / stage.s
        scale: stage.s
        transformOrigin: Item.TopLeft
        focus: true
        enabled: root.open
        Keys.onPressed: event => {
            const key = event.key;
            if (key === Qt.Key_Escape)
                root.close();
            else if (key === Qt.Key_Left || key === Qt.Key_PageUp)
                root.shift--;
            else if (key === Qt.Key_Right || key === Qt.Key_PageDown)
                root.shift++;
            else if (key === Qt.Key_Home)
                root.shift = 0;
            else if (key === Qt.Key_Space)
                root.toggleFocus();
            else
                return;
            event.accepted = true;
        }
        onSeenChanged: {
            let up = stage.seen;
            while (up && up !== col)
                up = up.parent;
            if (!up || stage.seen === col)
                return;
            const y = stage.seen.mapToItem(col, 0, 0).y;
            if (y < body.contentY + 6)
                body.contentY = Math.max(0, y - 6);
            else if (y + stage.seen.height + 6 > body.contentY + body.height)
                body.contentY = Math.max(0, Math.min(body.contentHeight, y + stage.seen.height + 6) - body.height);
        }

        Rectangle {
            id: panel

            readonly property real off: 92 - 24 * (1 - root.t)
            readonly property bool onTop: Theme.barAt === "top"

            x: panel.onTop ? (stage.width - width) / 2 : Math.min(panel.off, stage.width - width - 14)
            y: panel.onTop ? panel.off : (stage.height - height) / 2
            width: Math.min(440, stage.width - 28)
            height: Math.min(col.height + 52, stage.height - (panel.onTop ? 106 : 28))
            opacity: motion.fade
            radius: Theme.corner(36)
            color: Theme.surf("panels")
            border { width: 1; color: Theme.rim("panels") }

            MouseArea {
                anchors.fill: parent
            }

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
                                    text: root.speech.standaloneMonthName(root.month.getMonth(), Locale.ShortFormat).replace(".", "")
                                    font { pixelSize: 44; capitalization: Font.Capitalize }
                                }

                                Column {
                                    anchors { verticalCenter: parent.verticalCenter; verticalCenterOffset: 7 }
                                    spacing: 2

                                    Lb { text: root.month.getFullYear() }
                                    Lb { text: String(root.month.getMonth() + 1).padStart(2, "0"); px: 10 }
                                }
                            }

                            Tap {
                                enabled: root.shift !== 0
                                radius: 12
                                onTapped: root.shift = 0
                            }
                        }

                        Row {
                            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                            spacing: 10

                            Round { icon: "\u{F0141}"; onTapped: root.shift-- }
                            Round { icon: "\u{F0142}"; onTapped: root.shift++ }
                        }
                    }

                    Grid {
                        width: parent.width
                        columns: 7

                        Repeater {
                            model: 7

                            Text {
                                required property int index

                                width: col.width / 7
                                height: 28
                                horizontalAlignment: Text.AlignHCenter
                                textFormat: Text.PlainText
                                text: root.speech.standaloneDayName((root.firstDay + index) % 7, Locale.NarrowFormat).toUpperCase()
                                font { family: Theme.mono; pixelSize: 11 }
                                color: Theme.grey
                            }
                        }

                        Repeater {
                            model: 42

                            Item {
                                id: day

                                required property int index
                                readonly property date d: new Date(root.month.getFullYear(), root.month.getMonth(), day.index - root.lead + 1)
                                readonly property bool own: day.d.getMonth() === root.month.getMonth()
                                readonly property bool now: day.d.toDateString() === root.today.toDateString()

                                width: col.width / 7
                                height: stage.low ? 30 : 46

                                Rectangle {
                                    anchors.centerIn: parent
                                    visible: day.now
                                    width: Math.min(38, parent.height)
                                    height: width
                                    radius: width / 2
                                    color: Theme.fg
                                }

                                Text {
                                    anchors.centerIn: parent
                                    text: day.d.getDate()
                                    font { family: Theme.mono; pixelSize: 14 }
                                    color: day.now ? Theme.ink : !day.own ? Theme.mute : day.d.getDay() % 6 === 0 ? Theme.grey : Theme.fg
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
                            model: ScriptModel {
                                objectProp: "id"
                                values: root.notes.slice(0, 50)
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

    component Round: Rectangle {
        id: round

        property string icon

        signal tapped

        width: 44
        height: 44
        radius: 22
        color: Theme.tile("panels")

        Icon {
            anchors.centerIn: parent
            text: round.icon
        }

        Tap {
            onTapped: round.tapped()
        }
    }
}
