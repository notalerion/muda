// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import Caelestia.Scheme
import qs.components
import qs.components.controls
import qs.services
import qs.modules.nexus
import qs.modules.nexus.common

// The clock of the system: by itself or by hand, the zone, the time in other places
PageBase {
    id: root

    readonly property var lang: SettingsKit.services?.timelang ?? null
    readonly property var clock: root.lang?.clock ?? ({})
    readonly property bool can: root.clock.ok !== false && !root.lang?.busy
    property string day
    property string hour
    readonly property date byHand: {
        const [y, m, d] = root.day.split("-").map(Number);
        const [h, min] = root.hour.split(":").map(Number);
        return new Date(y, m - 1, d, h, min);
    }
    // "2026-02-31" would be another day
    readonly property bool valid: /^20\d\d-\d\d-\d\d$/.test(root.day) && /^([01]\d|2[0-3]):[0-5]\d$/.test(root.hour) && Qt.formatDate(root.byHand, "yyyy-MM-dd") === root.day

    title: Tr.tr("Date & time")
    isSubPage: true
    Component.onCompleted: {
        root.day = Qt.formatDate(new Date(), "yyyy-MM-dd");
        root.hour = Qt.formatTime(new Date(), "HH:mm");
        root.lang?.load();
    }

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        StyledText {
            Layout.alignment: Qt.AlignHCenter
            text: Time.date.toLocaleTimeString(Tr.locale, Locale.ShortFormat)
            font: Tokens.font.title.large
        }

        StyledText {
            Layout.alignment: Qt.AlignHCenter
            Layout.bottomMargin: Tokens.spacing.medium
            text: Time.date.toLocaleDateString(Tr.locale, Locale.LongFormat)
            color: Colours.palette.onSurfaceVariant
        }

        NoteText {
            bad: true
            text: root.clock.ok === false ? Tr.tr("The clock can be changed here only with the time service of systemd, which does not answer.") : root.lang?.error ?? ""
        }

        SectionHeader {
            text: Tr.tr("Time zone")
        }

        ToggleRow {
            first: true
            disabled: root.clock.ok === false
            text: Tr.tr("Set the time zone by itself")
            subtext: Tr.tr("Asks ip-api.com where the network is")
            checked: Boolean(root.lang?.autoZone)
            onToggled: root.lang.setAutoZone(checked)
        }

        PickRow {
            last: true
            page: root
            enabled: root.can && !root.lang?.autoZone
            icon: "globe"
            label: Tr.tr("Time zone")
            choices: (root.lang?.zones ?? []).map(z => ({ text: z.text, value: z.id }))
            value: root.clock.zone ?? ""
            fallbackText: root.clock.zone ?? ""
            onPicked: value => root.lang.setZone(value)
        }

        SectionHeader {
            text: Tr.tr("Clock")
        }

        ToggleRow {
            first: true
            disabled: !root.clock.canAuto || !root.can
            text: Tr.tr("Set the time by itself")
            subtext: root.clock.ok !== false && root.clock.zone && !root.clock.canAuto ? Tr.tr("No program that asks a time server is installed") : root.clock.server ? Tr.tr("Time server: %1").arg(root.clock.server) : ""
            checked: Boolean(root.clock.auto)
            onToggled: root.lang.setAuto(checked)
        }

        RowButton {
            last: Boolean(root.clock.auto)
            icon: "sync"
            text: root.lang?.busy === "sync" ? Tr.tr("Asking the time server...") : Tr.tr("Set it right now")
            subtext: root.clock.last > 0 ? Tr.tr("Last time: %1").arg(new Date(root.clock.last).toLocaleString(Tr.locale, Locale.ShortFormat)) : root.clock.synced ? Tr.tr("The clock is right") : Tr.tr("Not done yet")
            disabled: !root.clock.canSync || !root.can
            onClicked: root.lang.sync()
        }

        TextFieldRow {
            visible: !root.clock.auto
            enabled: root.can
            label: Tr.tr("Date")
            subtext: Tr.tr("Year-month-day")
            maximumLength: 10
            value: root.day
            onValueEdited: value => root.day = value
        }

        TextFieldRow {
            visible: !root.clock.auto
            enabled: root.can
            label: Tr.tr("Time")
            subtext: Tr.tr("Hours:minutes, from 00:00 to 23:59")
            maximumLength: 5
            value: root.hour
            onValueEdited: value => root.hour = value
        }

        RowButton {
            visible: !root.clock.auto
            last: true
            icon: "check"
            text: Tr.tr("Set this date and time")
            subtext: root.valid ? root.byHand.toLocaleString(Tr.locale, Locale.LongFormat) : Tr.tr("This is not a date and time")
            disabled: !root.valid || !root.can
            onClicked: root.lang.setTime(root.byHand)
        }

        SectionHeader {
            text: Tr.tr("Time in other places")
        }

        Repeater {
            model: root.lang?.clocks ?? []

            RowButton {
                id: other

                required property string modelData
                required property int index
                readonly property date there: root.lang.dateIn(other.modelData, Time.date)

                first: other.index === 0
                icon: "schedule"
                text: `${other.there.toLocaleTimeString(Tr.locale, Locale.ShortFormat)}  ${root.lang.zoneName(other.modelData)}`
                subtext: `${other.there.toLocaleDateString(Tr.locale, Locale.LongFormat)}. ${Tr.tr("Click to remove")}`
                trailingIcon: "delete"
                onClicked: root.lang.removeClock(other.modelData)
            }
        }

        PickRow {
            first: (root.lang?.clocks.length ?? 0) === 0
            last: true
            page: root
            icon: "add"
            label: Tr.tr("Add a place")
            choices: (root.lang?.zones ?? []).filter(z => !root.lang.clocks.includes(z.id)).map(z => ({ text: z.text, value: z.id }))
            onPicked: value => root.lang.addClock(value)
        }
    }
}
