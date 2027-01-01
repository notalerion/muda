pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import qs.components.controls
import qs.pieces
import qs.modules.nexus
import qs.modules.nexus.common

PageBase {
    id: root

    // Notification fullscreen visibility, ordered to match config::NotifsFullscreen (On, Off)
    readonly property list<MenuItem> notifFullscreenItems: [
        MenuItem {
            text: Tr.trCtx("On", "show notifications over fullscreen apps")
            icon: "notifications"
        },
        MenuItem {
            text: Tr.trCtx("Off", "show notifications over fullscreen apps")
            icon: "notifications_off"
        }
    ]

    // Toast fullscreen visibility, mapped to GlobalConfig.utilities.toasts.fullscreen
    readonly property list<MenuItem> toastFullscreenItems: [
        MenuItem {
            text: Tr.trCtx("Off", "show toasts over fullscreen apps")
            icon: "notifications_off"
        },
        MenuItem {
            text: Tr.trCtx("Important", "show toasts over fullscreen apps: important ones only")
            icon: "priority_high"
        },
        MenuItem {
            text: Tr.trCtx("On", "show toasts over fullscreen apps")
            icon: "notifications"
        }
    ]
    readonly property list<string> toastFullscreenValues: ["off", "important", "all"]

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
    isSubPage: true

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        // Notifications
        SectionHeader {
            first: true
            text: Tr.tr("Notifications")
        }

        ToggleRow {
            first: true
            icon.name: "notifications_off"
            text: Tr.tr("Do not disturb")
            subtext: Tr.tr("Notifications go straight to the list")
            checked: Boolean(root.notices?.dnd)
            onToggled: root.notices.toggleDnd()
        }

        SelectRow {
            icon: "expand_content"
            label: Tr.tr("Show in fullscreen")
            subtext: Tr.tr("Whether notifications appear over fullscreen apps")
            menuItems: root.notifFullscreenItems
            active: root.notifFullscreenItems[GlobalConfig.notifs.fullscreen]
            onSelected: item => GlobalConfig.notifs.fullscreen = root.notifFullscreenItems.indexOf(item)
        }

        ToggleRow {
            icon.name: "tv"
            text: Tr.tr("Quiet while the screen is shared")
            subtext: Tr.tr("Ends by itself. Alarms, calls and warnings still come")
            checked: Boolean(SettingsKit.services?.notifications?.quietWhile?.share)
            onToggled: SettingsKit.services?.notifications?.setQuietWhile("share", checked)
        }

        ToggleRow {
            icon.name: "videocam"
            text: Tr.tr("Quiet while the screen is recorded")
            checked: Boolean(SettingsKit.services?.notifications?.quietWhile?.record)
            onToggled: SettingsKit.services?.notifications?.setQuietWhile("record", checked)
        }

        ToggleRow {
            icon.name: "schedule"
            text: Tr.tr("Quiet at these times")
            subtext: root.times?.note ?? ""
            checked: Boolean(root.times?.planned)
            onToggled: root.times?.setOn(checked)
        }

        ChoiceRow {
            visible: Boolean(root.times?.planned)
            label: Tr.tr("From")
            choices: root.times?.fromChoices ?? []
            value: root.times?.from ?? null
            onPicked: value => root.times.setHours(value, root.times.to)
        }

        ChoiceRow {
            visible: Boolean(root.times?.planned)
            label: Tr.tr("To")
            choices: root.times?.toChoices ?? []
            value: root.times?.to ?? null
            onPicked: value => root.times.setHours(root.times.from, value)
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

                Repeater {
                    model: root.times?.dayChoices ?? []

                    ToggleRow {
                        id: day

                        required property var modelData
                        readonly property bool on: root.times.days.includes(day.modelData.value)
                        readonly property bool lastOne: day.on && root.times.days.length === 1

                        text: day.modelData.text
                        disabled: day.lastOne
                        checked: day.on
                        onToggled: root.times.setDay(day.modelData.value, checked)
                    }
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

                NoteText {
                    visible: root.notices.sendersThrough.length === 0
                    text: Tr.tr("No program may do that yet")
                }

                Repeater {
                    model: KeyedRows {
                        objectProp: "id"
                        rows: root.notices.sendersThrough
                    }

                    ToggleRow {
                        id: through

                        required property var modelData

                        text: through.modelData.name
                        subtext: through.modelData.within
                        checked: through.modelData.through
                        onToggled: root.notices.chooseSender(through.modelData.id, { through: checked })
                    }
                }
            }
        }

        ChoiceRow {
            visible: !root.popupsOfShell
            last: true
            icon: "schedule"
            label: Tr.tr("Dismiss notifications after")
            fallbackText: root.timeText(SettingsData.notificationTime)
            choices: [5, 7, 15, 30, 60, 0].map(s => ({ text: root.timeText(s), value: s }))
            value: SettingsData.notificationTime
            onPicked: value => SettingsData.setNotificationTime(value)
        }

        ToggleRow {
            visible: root.popupsOfShell
            text: Tr.tr("Expire automatically")
            subtext: Tr.tr("Dismiss notifications after their timeout")
            checked: GlobalConfig.notifs.expire
            onToggled: GlobalConfig.notifs.expire = checked
        }

        ToggleRow {
            visible: root.popupsOfShell
            text: Tr.tr("Open expanded")
            subtext: Tr.tr("Show notifications expanded by default")
            checked: GlobalConfig.notifs.openExpanded
            onToggled: GlobalConfig.notifs.openExpanded = checked
        }

        StepperRow {
            visible: root.popupsOfShell
            label: Tr.tr("Default timeout")
            // TRANSLATORS: ms is the millisecond unit, leave it untranslated
            subtext: Tr.tr("Time before a notification dismisses (ms)")
            value: GlobalConfig.notifs.defaultExpireTimeout
            from: 1000
            to: 60000
            stepSize: 500
            onMoved: v => GlobalConfig.notifs.defaultExpireTimeout = Math.round(v)
        }

        StepperRow {
            visible: root.popupsOfShell
            last: true
            label: Tr.tr("Group preview count")
            subtext: Tr.tr("Notifications shown per group before collapsing")
            value: GlobalConfig.notifs.groupPreviewNum
            from: 1
            to: 10
            stepSize: 1
            onMoved: v => GlobalConfig.notifs.groupPreviewNum = Math.round(v)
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

                        ToggleRow {
                            icon.name: "notifications"
                            text: Tr.tr("Show notifications")
                            checked: row.modelData.on
                            onToggled: root.notices.chooseSender(row.modelData.id, { on: checked })
                        }

                        ToggleRow {
                            icon.name: "volume_up"
                            text: Tr.tr("Play a sound")
                            disabled: !row.modelData.on
                            checked: row.modelData.sound
                            onToggled: root.notices.chooseSender(row.modelData.id, { sound: checked })
                        }

                        ToggleRow {
                            icon.name: "priority_high"
                            text: Tr.tr("May disturb even when it is quiet")
                            disabled: !row.modelData.on
                            checked: row.modelData.through
                            onToggled: root.notices.chooseSender(row.modelData.id, { through: checked })
                        }

                        ToggleRow {
                            visible: !SettingsKit.active
                            icon.name: "lock"
                            text: Tr.tr("Show its text on the lock screen")
                            checked: row.modelData.lock
                            onToggled: root.notices.chooseSender(row.modelData.id, { lock: checked })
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

        ColumnLayout {
            visible: root.popupsOfShell
            Layout.fillWidth: true
            spacing: Tokens.spacing.extraSmall / 2

            // Toasts
            SectionHeader {
                text: Tr.tr("Toasts")
            }

            SelectRow {
                first: true
                label: Tr.tr("Show in fullscreen")
                subtext: Tr.tr("Whether toasts appear over fullscreen apps")
                menuItems: root.toastFullscreenItems
                active: root.toastFullscreenItems[Math.max(0, root.toastFullscreenValues.indexOf(GlobalConfig.utilities.toasts.fullscreen))]
                onSelected: item => GlobalConfig.utilities.toasts.fullscreen = root.toastFullscreenValues[root.toastFullscreenItems.indexOf(item)]
            }

            StepperRow {
                last: true
                label: Tr.tr("Visible toasts")
                subtext: Tr.tr("Maximum number of toasts shown at once")
                value: GlobalConfig.utilities.maxToasts
                from: 1
                to: 10
                stepSize: 1
                onMoved: v => GlobalConfig.utilities.maxToasts = Math.round(v)
            }

            // Toast events
            SectionHeader {
                text: Tr.tr("Toast events")
            }

            ToggleRow {
                first: true
                text: Tr.tr("Charging changes")
                checked: GlobalConfig.utilities.toasts.chargingChanged
                onToggled: GlobalConfig.utilities.toasts.chargingChanged = checked
            }

            ToggleRow {
                text: Tr.tr("Game mode changes")
                checked: GlobalConfig.utilities.toasts.gameModeChanged
                onToggled: GlobalConfig.utilities.toasts.gameModeChanged = checked
            }

            ToggleRow {
                text: Tr.tr("Do not disturb changes")
                checked: GlobalConfig.utilities.toasts.dndChanged
                onToggled: GlobalConfig.utilities.toasts.dndChanged = checked
            }

            ToggleRow {
                text: Tr.tr("Audio output changes")
                checked: GlobalConfig.utilities.toasts.audioOutputChanged
                onToggled: GlobalConfig.utilities.toasts.audioOutputChanged = checked
            }

            ToggleRow {
                text: Tr.tr("Audio input changes")
                checked: GlobalConfig.utilities.toasts.audioInputChanged
                onToggled: GlobalConfig.utilities.toasts.audioInputChanged = checked
            }

            ToggleRow {
                text: Tr.tr("Caps lock changes")
                checked: GlobalConfig.utilities.toasts.capsLockChanged
                onToggled: GlobalConfig.utilities.toasts.capsLockChanged = checked
            }

            ToggleRow {
                text: Tr.tr("Num lock changes")
                checked: GlobalConfig.utilities.toasts.numLockChanged
                onToggled: GlobalConfig.utilities.toasts.numLockChanged = checked
            }

            ToggleRow {
                text: Tr.tr("Keyboard layout changes")
                checked: GlobalConfig.utilities.toasts.kbLayoutChanged
                onToggled: GlobalConfig.utilities.toasts.kbLayoutChanged = checked
            }

            ToggleRow {
                text: Tr.tr("VPN changes")
                checked: GlobalConfig.utilities.toasts.vpnChanged
                onToggled: GlobalConfig.utilities.toasts.vpnChanged = checked
            }

            ToggleRow {
                last: true
                text: Tr.tr("Now playing")
                checked: GlobalConfig.utilities.toasts.nowPlaying
                onToggled: GlobalConfig.utilities.toasts.nowPlaying = checked
            }
        }
    }
}
