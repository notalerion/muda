// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import qs.services
import qs.modules.nexus
import qs.modules.nexus.common

PageBase {
    id: root

    readonly property var power: SettingsKit.services?.power ?? null
    readonly property var words: root.power?.choices ?? null
    readonly property var charge: SettingsKit.services?.battery ?? null
    readonly property bool oneLine: SettingsKit.hasComponent("TimesRow")
    readonly property string batteryText: {
        const left = root.power?.secondsLeft ?? 0;
        if (Reserve.on)
            return Reserve.leftText;
        if (Reserve.showReal && Reserve.enabled)
            return Tr.tr("Really %1%").arg(Reserve.realPercent);
        if (root.charge?.resting)
            return Tr.tr("Plugged in, not charging");
        if (root.power?.charging)
            return left > 0 ? Tr.tr("Full in %1").arg(root.words.remaining(left)) : Tr.tr("Charging");
        return left > 0 ? Tr.tr("%1 left").arg(root.words.remaining(left)) : Tr.tr("On battery");
    }

    title: Tr.tr("Power")
    Component.onCompleted: {
        Power.holdReasons(true);
        root.charge?.refresh();
    }
    Component.onDestruction: Power.holdReasons(false)

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        Group {
            first: true
            visible: Power.hasBattery

            LevelRow {
                label: Tr.tr("Battery")
                value: `${Power.percent}%  ·  ${root.batteryText}`
                headline: `${Power.percent}%`
                detail: root.batteryText
                level: Power.percent / 100
                bad: Power.percent <= 20
            }
        }

        Group {
            visible: Power.hasBattery && Boolean(root.charge?.way)
            title: Tr.tr("Charging")

            ChoiceRow {
                visible: Boolean(root.charge?.available)
                label: Tr.tr("Charge limit")
                subtext: Tr.tr("Lasts longer when it is not kept full")
                fallbackText: `${root.charge?.limit ?? 100}%`
                choices: (root.charge?.choices ?? []).map(n => ({ text: n === 100 ? Tr.tr("Off") : n === 0 ? Tr.tr("Limit chosen by the system") : `${n}%`, value: n }))
                value: root.charge?.limit
                onPicked: value => root.charge.setLimit(value)
            }

            ToggleRow {
                visible: Boolean(root.charge?.once) || Boolean(root.charge?.limited && root.charge?.pluggedIn)
                text: Tr.tr("Charge to 100% once")
                subtext: Tr.tr("Back to the limit when it is full or unplugged")
                checked: Boolean(root.charge?.once)
                onToggled: checked ? root.charge.fullOnce() : root.charge.restore()
            }

            NoteText {
                text: root.charge?.way === "missing" ? Tr.tr("This battery can stop charging at a limit, but no program here can set it. The package asusctl does it on ASUS laptops.") : ""
            }
        }

        Group {
            visible: Boolean(root.power?.hasProfiles)
            title: Tr.tr("Power mode")

            ChoiceRow {
                label: Tr.tr("Mode")
                subtext: Tr.tr("Less power or more speed")
                choices: root.words?.modes ?? []
                value: root.power?.profile
                onPicked: value => root.power.setProfile(value)
            }
        }

        Group {
            visible: Power.hasBattery
            title: Tr.tr("Energy saver")

            ToggleRow {
                text: Tr.tr("Energy saver")
                subtext: Tr.tr("60 Hz, no blur and shadows, short animations, less power")
                checked: Saver.on
                onToggled: Saver.set(checked)
            }

            ChoiceRow {
                label: Tr.tr("Turns on by itself")
                fallbackText: `${Power.saverBelow}%`
                choices: root.words?.saver ?? []
                value: Power.saverBelow
                onPicked: value => Power.setSaverBelow(value)
            }
        }

        Group {
            visible: Power.hasBattery
            title: Tr.tr("Backup power")

            ToggleRow {
                text: Tr.tr("Keep a part of the battery back")
                subtext: Reserve.enabled ? Tr.tr("The charge you see leaves out the last %1%. At 0% it gives you time to save your work").arg(Reserve.held) : Tr.tr("The charge you see is all there is")
                checked: Reserve.enabled
                onToggled: Reserve.setEnabled(checked)
            }

            ToggleRow {
                visible: Reserve.enabled
                text: Tr.tr("Show the real charge as well")
                checked: Reserve.showReal
                onToggled: Reserve.setShowReal(checked)
            }
        }

        Group {
            title: Tr.tr("Keep awake")

            ToggleRow {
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
                id: until

                smallField: true
                label: Tr.tr("Until a time")
                subtext: Tr.tr("Today or tomorrow, such as 18:30")
                placeholderText: "18:30"
                maximumLength: 5
                onAccepted: time => {
                    if (Power.keepAwakeUntil(time))
                        until.clear();
                }
            }

            ToggleRow {
                text: Tr.tr("Keep the screen on")
                subtext: Tr.tr("Off: it may go dark and lock while everything goes on")
                checked: Power.awakeScreen
                onToggled: Power.setAwake("screen", checked)
            }

            ToggleRow {
                visible: Power.hasLid
                text: Tr.tr("With the lid closed too")
                subtext: Tr.tr("Locks and goes dark, but does not sleep")
                checked: Power.awakeLid
                onToggled: Power.setAwake("lid", checked)
            }

            ChipRow {
                visible: Power.hasBattery
                label: Tr.tr("Ends when the battery is at")
                choices: root.words?.floor ?? []
                value: Power.awakeFloor
                onPicked: level => Power.setAwake("floor", level)
            }

            TextFieldRow {
                label: Tr.tr("While one of these runs")
                subtext: Tr.tr("Names, with commas")
                placeholderText: "rsync, blender"
                value: Power.awakePrograms.join(", ")
                onEditingFinished: names => {
                    if (Power.programNames(names).join() !== Power.awakePrograms.join())
                        Power.setAwake("programs", names);
                }
            }

            ChipRow {
                visible: choices.length > 0
                label: Tr.tr("Add an open program")
                choices: root.words?.programs ?? []
                onPicked: name => root.words.addProgram(name)
            }
        }

        Group {
            visible: Power.awakeReasons.length > 0
            title: Tr.tr("Keeping this computer awake now")

            Repeater {
                model: Power.awakeReasons

                InfoRow {
                    required property var modelData

                    label: modelData.kind === "user" ? Tr.tr("You, with Keep awake") : modelData.name || Tr.tr("Unknown app")
                    subtext: modelData.detail
                }
            }
        }

        Repeater {
            model: Power.hasBattery ? ["ac", "battery"] : ["ac"]

            ColumnLayout {
                id: source

                required property string modelData
                readonly property string where: !Power.hasBattery ? "" : source.modelData === "ac" ? Tr.tr("Plugged in") : Tr.tr("On battery")
                readonly property var plan: Power.plans[source.modelData]

                Layout.fillWidth: true
                spacing: Tokens.spacing.extraSmall / 2

                Group {
                    title: [source.where, Tr.tr("When idle"), root.oneLine ? Tr.tr("Minutes") : ""].filter(Boolean).join(" · ")

                    TimesRow {
                        visible: root.oneLine
                        events: (root.words?.steps ?? []).map(s => ({ key: s.key, title: s.text, seconds: source.plan[s.key] }))
                        onPicked: (key, seconds) => Power.setPlan(source.modelData, key, seconds)
                    }

                    Repeater {
                        model: root.oneLine ? [] : root.words?.steps ?? []

                        ChoiceRow {
                            id: step

                            required property var modelData

                            label: step.modelData.text
                            fallbackText: root.words.span(source.plan[step.modelData.key])
                            choices: root.words.times
                            value: source.plan[step.modelData.key]
                            onPicked: value => Power.setPlan(source.modelData, step.modelData.key, value)
                        }
                    }
                }

                Group {
                    title: [source.where, Power.hasLid ? Tr.tr("Buttons and lid") : Tr.tr("Buttons")].filter(Boolean).join(" · ")

                    Repeater {
                        model: root.words?.buttons ?? []

                        ChoiceRow {
                            id: button

                            required property var modelData

                            menuOnTop: true
                            label: button.modelData.text
                            subtext: button.modelData.sub
                            fallbackText: source.plan[button.modelData.key] === "sleep" ? Tr.tr("Sleep") : Tr.tr("Hibernate")
                            choices: root.words.actions
                            value: source.plan[button.modelData.key]
                            onPicked: value => Power.setPlan(source.modelData, button.modelData.key, value)
                        }
                    }
                }
            }
        }
    }
}
