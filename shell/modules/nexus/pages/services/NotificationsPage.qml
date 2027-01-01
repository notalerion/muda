pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import qs.components.controls
import qs.pieces
import qs.modules.nexus
import qs.modules.nexus.common

RowsPage {
    id: root

    readonly property var notices: SettingsKit.services?.notifications ?? null
    readonly property bool popupsOfShell: root.notices?.toastsAreDrawn ?? true
    readonly property var senders: root.notices?.senders ?? []
    property int shown: 8
    property string openSender: ""
    readonly property var times: root.notices?.times ?? null
    property bool daysOpen: false
    property bool throughOpen: false

    function timeText(seconds: int): string {
        return seconds === 0 ? Tr.tr("Until I close them") : Tr.tr("%1 seconds").arg(seconds);
    }

    title: Tr.tr("Notifications")

    Group {
        first: true
        title: Tr.tr("Notifications")

        RowTable {
            table: [
                { text: Tr.tr("Do not disturb"), about: Tr.tr("Notifications go straight to the list"), icon: "notifications_off", get: () => root.notices?.dnd, set: () => root.notices.toggleDnd() },
                // The values are those of config::NotifsFullscreen
                {
                    key: "notifs.fullscreen", text: Tr.tr("Show in fullscreen"), about: Tr.tr("Whether notifications appear over fullscreen apps"), icon: "expand_content",
                    choices: [
                        { text: Tr.trCtx("On", "show notifications over fullscreen apps"), value: 0, icon: "notifications" },
                        { text: Tr.trCtx("Off", "show notifications over fullscreen apps"), value: 1, icon: "notifications_off" }
                    ]
                },
                { text: Tr.tr("Quiet while the screen is shared"), about: Tr.tr("Ends by itself. Alarms, calls and warnings still come"), icon: "tv", get: () => root.notices?.quietWhile?.share, set: on => root.notices?.setQuietWhile("share", on) },
                { text: Tr.tr("Quiet while the screen is recorded"), icon: "videocam", get: () => root.notices?.quietWhile?.record, set: on => root.notices?.setQuietWhile("record", on) },
                { text: Tr.tr("Quiet at these times"), about: () => root.times?.note, icon: "schedule", get: () => root.times?.planned, set: on => root.times?.setOn(on) },
                { text: Tr.tr("From"), shown: () => root.times?.planned, choices: () => root.times?.fromChoices, get: () => root.times?.from, set: value => root.times.setHours(value, root.times.to) },
                { text: Tr.tr("To"), shown: () => root.times?.planned, choices: () => root.times?.toChoices, get: () => root.times?.to, set: value => root.times.setHours(root.times.from, value) }
            ]
            everywhere: true
        }

        FoldRow {
            visible: Boolean(root.times?.planned)
            icon: "calendar_month"
            text: Tr.tr("On these days")
            value: root.times?.daysText ?? ""
            open: root.daysOpen
            onClicked: root.daysOpen = !root.daysOpen

            ColumnLayout {
                spacing: Tokens.spacing.extraSmall / 2

                RowTable {
                    table: [
                        {
                            each: () => root.times?.dayChoices,
                            row: day => ({
                                id: day.value, text: day.text, off: () => root.times.days.length === 1 && root.times.days.includes(day.value),
                                get: () => root.times.days.includes(day.value), set: on => root.times.setDay(day.value, on)
                            })
                        }
                    ]
                }
            }
        }

        FoldRow {
            icon: "priority_high"
            text: Tr.tr("May disturb even when it is quiet")
            subtext: root.notices?.sendersThroughNote ?? ""
            value: root.notices?.sendersThroughText ?? ""
            open: root.throughOpen
            onClicked: root.throughOpen = !root.throughOpen

            ColumnLayout {
                spacing: Tokens.spacing.extraSmall / 2

                RowTable {
                    table: [
                        { note: Tr.tr("No program may do that yet"), shown: () => root.notices.sendersThrough.length === 0 },
                        {
                            each: () => root.notices.sendersThrough,
                            row: sender => ({
                                id: sender.id, text: sender.name, about: sender.within,
                                get: () => sender.through, set: on => root.notices.chooseSender(sender.id, { through: on })
                            })
                        }
                    ]
                }
            }
        }

        RowTable {
            everywhere: true
            table: [
                {
                    text: Tr.tr("Dismiss notifications after"), icon: "schedule", shown: () => !root.popupsOfShell,
                    choices: [5, 7, 15, 30, 60, 0].map(s => ({ text: root.timeText(s), value: s })), otherwise: () => root.timeText(SettingsData.notificationTime),
                    get: () => SettingsData.notificationTime, set: value => SettingsData.setNotificationTime(value)
                },
                { key: "notifs.expire", text: Tr.tr("Expire automatically"), about: Tr.tr("Dismiss notifications after their timeout"), shown: () => root.popupsOfShell },
                { key: "notifs.openExpanded", text: Tr.tr("Open expanded"), about: Tr.tr("Show notifications expanded by default"), shown: () => root.popupsOfShell },
                // TRANSLATORS: ms is the millisecond unit, leave it untranslated
                { key: "notifs.defaultExpireTimeout", text: Tr.tr("Default timeout"), about: Tr.tr("Time before a notification dismisses (ms)"), from: 1000, to: 60000, step: 500, shown: () => root.popupsOfShell },
                { key: "notifs.groupPreviewNum", text: Tr.tr("Group preview count"), about: Tr.tr("Notifications shown per group before collapsing"), from: 1, to: 10, shown: () => root.popupsOfShell }
            ]
        }
    }

    SectionHeader {
        text: Tr.tr("Programs")
    }

    NoteText {
        text: root.senders.length > 0 ? root.notices.sendersNote : Tr.tr("No program has sent a notification yet")
    }

    Group {
        first: true

        Repeater {
            model: KeyedRows {
                objectProp: "id"
                rows: root.senders.slice(0, root.shown)
            }

            FoldRow {
                id: row

                required property var modelData

                icon: row.modelData.on ? "notifications" : "notifications_off"
                picture: SettingsKit.services?.apps?.iconForAny([row.modelData.icon, row.modelData.name]) ?? ""
                text: row.modelData.name
                subtext: row.modelData.within
                value: root.notices.senderState(row.modelData)
                open: root.openSender === row.modelData.id
                onClicked: root.openSender = row.open ? "" : row.modelData.id

                ColumnLayout {
                    spacing: Tokens.spacing.extraSmall / 2

                    RowTable {
                        table: [
                            { icon: "notifications", text: Tr.tr("Show notifications"), get: () => row.modelData.on, set: on => root.notices.chooseSender(row.modelData.id, { on }) },
                            {
                                icon: "volume_up", text: Tr.tr("Play a sound"), off: () => !row.modelData.on,
                                get: () => row.modelData.sound, set: on => root.notices.chooseSender(row.modelData.id, { sound: on })
                            },
                            {
                                icon: "priority_high", text: Tr.tr("May disturb even when it is quiet"), off: () => !row.modelData.on,
                                get: () => row.modelData.through, set: on => root.notices.chooseSender(row.modelData.id, { through: on })
                            },
                            {
                                icon: "lock", text: Tr.tr("Show its text on the lock screen"), shown: () => !SettingsKit.active,
                                get: () => row.modelData.lock, set: on => root.notices.chooseSender(row.modelData.id, { lock: on })
                            }
                        ]
                    }
                }
            }
        }

        RowButton {
            visible: root.senders.length > root.shown
            text: Tr.tr("Show all")
            onClicked: root.shown = root.senders.length
        }
    }

    NavRow {
        visible: SettingsKit.pageIndex("focus") >= 0
        Layout.topMargin: Tokens.spacing.large
        first: true
        last: true
        icon: "focus"
        text: Tr.tr("Focus")
        subtext: Tr.tr("Reduce distractions")
        onClicked: root.nState.go(SettingsKit.pageIndex("focus"))
    }

    SettingRows {
        visible: root.popupsOfShell
        title: Tr.tr("Toasts")
        everywhere: true
        table: [
            {
                key: "utilities.toasts.fullscreen", text: Tr.tr("Show in fullscreen"), about: Tr.tr("Whether toasts appear over fullscreen apps"),
                choices: [
                    { text: Tr.trCtx("Off", "show toasts over fullscreen apps"), value: "off", icon: "notifications_off" },
                    { text: Tr.trCtx("Important", "show toasts over fullscreen apps: important ones only"), value: "important", icon: "priority_high" },
                    { text: Tr.trCtx("On", "show toasts over fullscreen apps"), value: "all", icon: "notifications" }
                ]
            },
            { key: "utilities.maxToasts", text: Tr.tr("Visible toasts"), about: Tr.tr("Maximum number of toasts shown at once"), from: 1, to: 10 }
        ]
    }

    SettingRows {
        visible: root.popupsOfShell
        title: Tr.tr("Toast events")
        everywhere: true
        table: [
            { key: "utilities.toasts.chargingChanged", text: Tr.tr("Charging changes") },
            { key: "utilities.toasts.gameModeChanged", text: Tr.tr("Game mode changes") },
            { key: "utilities.toasts.dndChanged", text: Tr.tr("Do not disturb changes") },
            { key: "utilities.toasts.audioOutputChanged", text: Tr.tr("Audio output changes") },
            { key: "utilities.toasts.audioInputChanged", text: Tr.tr("Audio input changes") },
            { key: "utilities.toasts.capsLockChanged", text: Tr.tr("Caps lock changes") },
            { key: "utilities.toasts.numLockChanged", text: Tr.tr("Num lock changes") },
            { key: "utilities.toasts.kbLayoutChanged", text: Tr.tr("Keyboard layout changes") },
            { key: "utilities.toasts.vpnChanged", text: Tr.tr("VPN changes") },
            { key: "utilities.toasts.nowPlaying", text: Tr.tr("Now playing") }
        ]
    }
}
