// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import qs.services
import qs.modules.nexus.common

// Keep awake: for how long, what stays on, when it ends, and what keeps the machine awake now
PageBase {
    id: root

    readonly property var others: Power.openPrograms.filter(n => !Power.awakePrograms.includes(n))

    title: Tr.tr("Power")
    Component.onCompleted: Power.holdReasons(true)
    Component.onDestruction: Power.holdReasons(false)

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        SectionHeader {
            first: true
            text: Tr.tr("Keep awake")
        }

        ToggleRow {
            first: true
            text: Tr.tr("Keep awake")
            subtext: AwakeText.status
            checked: Power.awake
            onToggled: Power.keepAwake(checked ? 0 : -1)
        }

        ChipRow {
            label: Tr.tr("For how long")
            choices: AwakeText.times
            value: !Power.byHand || Power.awakeUntil > 0 ? null : 0
            onPicked: minutes => Power.keepAwake(minutes)
        }

        TextFieldRow {
            last: true
            smallField: true
            label: Tr.tr("Until a time")
            subtext: Tr.tr("Today or tomorrow, such as 18:30")
            placeholderText: "18:30"
            maximumLength: 5
            field.onAccepted: {
                if (Power.keepAwakeUntil(field.text))
                    clear();
            }
        }

        SectionHeader {
            text: Tr.tr("While it is awake")
        }

        ToggleRow {
            first: true
            last: !Power.hasLid && !Power.hasBattery
            text: Tr.tr("Keep the screen on")
            subtext: Tr.tr("Off: it may go dark, the work goes on")
            checked: Power.awakeScreen
            onToggled: Power.setAwake("screen", checked)
        }

        ToggleRow {
            visible: Power.hasLid
            last: !Power.hasBattery
            text: Tr.tr("With the lid closed too")
            subtext: Tr.tr("Locks and goes dark, but does not sleep")
            checked: Power.awakeLid
            onToggled: Power.setAwake("lid", checked)
        }

        ChipRow {
            visible: Power.hasBattery
            last: true
            label: Tr.tr("Ends when the battery is at")
            choices: [10, 15, 20, 30, 50].map(n => ({ text: `${n}%`, value: n }))
            value: Power.awakeFloor
            onPicked: level => Power.setAwake("floor", level)
        }

        SectionHeader {
            visible: Power.hasBattery
            text: Tr.tr("Backup power")
        }

        ToggleRow {
            visible: Power.hasBattery
            first: true
            last: !Reserve.enabled
            text: Tr.tr("Keep a part of the battery back")
            subtext: Reserve.enabled ? Tr.tr("The charge you see leaves out the last %1%. At 0% it gives you time to save your work").arg(Reserve.held) : Tr.tr("The charge you see is all there is")
            checked: Reserve.enabled
            onToggled: Reserve.setEnabled(checked)
        }

        ToggleRow {
            visible: Power.hasBattery && Reserve.enabled
            last: true
            text: Tr.tr("Show the real charge as well")
            subtext: Reserve.showReal ? Tr.tr("Really %1%").arg(Reserve.realPercent) : ""
            checked: Reserve.showReal
            onToggled: Reserve.setShowReal(checked)
        }

        SectionHeader {
            text: Tr.tr("While a program runs")
        }

        TextFieldRow {
            first: true
            last: root.others.length === 0
            label: Tr.tr("Programs")
            subtext: Tr.tr("Names, with commas")
            placeholderText: "rsync, blender"
            value: Power.awakePrograms.join(", ")
            onEditingFinished: names => {
                if (Power.programNames(names).join() !== Power.awakePrograms.join())
                    Power.setAwake("programs", names);
            }
        }

        ChipRow {
            visible: root.others.length > 0
            last: true
            label: Tr.tr("Open now")
            choices: root.others.map(n => ({ text: n, value: n }))
            onPicked: name => Power.setAwake("programs", [...Power.awakePrograms, name].join(","))
        }

        SectionHeader {
            visible: reasons.count > 0
            text: Tr.tr("Keeping this computer awake now")
        }

        Repeater {
            id: reasons

            model: Power.awakeReasons

            InfoRow {
                required property var modelData
                required property int index

                first: index === 0
                last: index === reasons.count - 1
                label: modelData.kind === "user" ? Tr.tr("You, with Keep awake") : modelData.name || Tr.tr("Unknown app")
                subtext: modelData.detail
                value: ""
            }
        }
    }
}
