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
    readonly property var chargerSide: SettingsKit.services?.chargerSide ?? null
    readonly property var use: SettingsKit.services?.batteryUse ?? null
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
        root.use?.refresh();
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
                sign: root.power?.charging ? "battery-charge" : Power.percent >= 95 ? "battery-full" : `battery-${Math.floor(Power.percent / 10)}`
                level: Power.percent / 100
                bad: Power.percent <= 20
            }

            Repeater {
                model: root.charge?.ages ?? []

                InfoRow {
                    required property var modelData

                    label: modelData.title
                    subtext: modelData.meaning
                    value: modelData.cycles
                }
            }
        }

        Group {
            visible: Boolean(root.use?.available)
            title: Tr.tr("Battery usage")
            icon: "battery"
            about: Tr.tr("The charge of the last 24 hours and what used it")
            open: true

            GraphRow {
                label: Tr.tr("Charge, last 24 hours")
                source: root.use
                which: 0
            }

            ChoiceRow {
                label: Tr.tr("What used the battery")
                choices: root.use?.spans ?? []
                value: root.use?.span ?? null
                onPicked: value => root.use.span = value
            }

            Repeater {
                model: root.use?.programs ?? []

                InfoRow {
                    required property var modelData

                    label: modelData.name
                    value: modelData.text
                    icon: modelData.sign
                    picture: modelData.picture
                }
            }

            NoteText {
                text: root.use?.note ?? ""
            }

            ConfirmRow {
                visible: root.use?.empty === false
                action: Tr.tr("Clear battery usage")
                question: Tr.tr("Press again to clear it")
                onConfirmed: root.use.clear()
            }
        }

        Group {
            visible: Power.hasBattery && Boolean(root.charge?.way)
            title: Tr.tr("Charging")

            ChoiceRow {
                visible: Boolean(root.charge?.available)
                icon: "battery"
                label: Tr.tr("Charge limit")
                subtext: root.charge?.once ? Tr.tr("Charging to 100% this time, then back to the limit") : root.charge?.resting ? Tr.tr("Plugged in, not charging: the limit is reached") : Tr.tr("Lasts longer when it is not kept full: 80% is balanced, 60% for one that is always plugged in")
                fallbackText: `${root.charge?.limit ?? 100}%`
                choices: (root.charge?.choices ?? []).map(n => ({ text: n === 100 ? Tr.tr("Off") : n === 0 ? Tr.tr("Limit chosen by the system") : `${n}%`, value: n }))
                value: root.charge?.limit
                onPicked: value => root.charge.setLimit(value)
            }

            ToggleRow {
                visible: Boolean(root.charge?.once) || Boolean(root.charge?.limited && root.charge?.pluggedIn)
                icon.name: "battery"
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
                icon: "speed"
                label: Tr.tr("Mode")
                subtext: Tr.tr("Less power or more speed")
                choices: root.words?.modes ?? []
                value: root.power?.profile
                onPicked: value => root.power.setProfile(value)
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
                    icon: "screen_sleep"
                    about: Tr.tr("Choose what happens when your device is idle for a specified time")
                    open: true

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
                    icon: "button_controls"
                    about: Tr.tr("Choose what happens when you interact with your device's physical controls")

                    Repeater {
                        model: root.words?.buttons ?? []

                        ChoiceRow {
                            id: button

                            required property var modelData

                            menuOnTop: true
                            label: button.modelData.text
                            subtext: button.modelData.sub
                            fallbackText: root.words.actionText(source.plan[button.modelData.key])
                            choices: root.words.actions
                            value: source.plan[button.modelData.key]
                            onPicked: value => Power.setPlan(source.modelData, button.modelData.key, value)
                        }
                    }
                }
            }
        }

        Group {
            visible: Power.hasBattery
            title: Tr.tr("Energy saver")
            icon: "battery_saver"
            about: Tr.tr("Reduce power consumption and increase battery life")
            value: Saver.on ? Tr.tr("On") : Tr.tr("Off")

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
            visible: Boolean(root.chargerSide?.canRemember || root.chargerSide?.canSlow)
            title: Tr.tr("Screen on battery")

            ToggleRow {
                visible: Boolean(root.chargerSide?.canRemember)
                icon.name: "brightness"
                text: Tr.tr("Remember the brightness for battery and charger")
                subtext: root.chargerSide?.roomLeads ? Tr.tr("Now the light of the room sets the brightness") : Tr.tr("What you set on one side comes back there")
                checked: Boolean(root.chargerSide?.remembers)
                onToggled: root.chargerSide.setRemembers(checked)
            }

            ToggleRow {
                visible: Boolean(root.chargerSide?.canSlow)
                icon.name: "refresh_rate"
                text: Tr.tr("Lower refresh rate on battery")
                subtext: Tr.tr("Saves power, movement is less smooth")
                checked: Boolean(root.chargerSide?.slower)
                onToggled: root.chargerSide.setSlower(checked)
            }
        }

        Group {
            visible: Power.hasBattery
            title: Tr.tr("Backup power")
            icon: "battery"
            about: Reserve.on ? Reserve.leftText : Tr.tr("When the battery shows 0%, a part kept back gives you time to save your work")
            value: Reserve.enabled ? Tr.tr("On") : Tr.tr("Off")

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
            icon: "coffee"
            about: Tr.tr("Keep the screen on and the device awake for a while")
            value: !Power.awake ? Tr.tr("Off") : root.words?.awakeEnd || Tr.tr("On")
            open: Power.awakeReasons.length > 0

            ToggleRow {
                text: Tr.tr("Keep awake")
                subtext: AwakeText.status
                checked: Power.awake
                onToggled: Power.keepAwake(checked ? 0 : -1)
            }

            ChipRow {
                label: Tr.tr("For how long")
                fallbackText: root.words?.awakeText ?? ""
                choices: AwakeText.times
                value: !Power.byHand || Power.awakeUntil > 0 ? null : 0
                onPicked: minutes => Power.keepAwake(minutes)
            }

            TextFieldRow {
                id: until

                property string refused

                validate: time => time === "" || time !== until.refused
                errorText: Tr.tr("A time such as %1").arg(until.placeholderText)
                smallField: true
                label: Tr.tr("Until a time")
                subtext: Tr.tr("Today or tomorrow, such as 18:30, then Enter")
                placeholderText: "18:30"
                maximumLength: 5
                onAccepted: time => {
                    until.refused = Power.keepAwakeUntil(time) ? "" : time;
                    if (until.refused === "")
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
                fallbackText: Tr.tr("Choose")
                choices: root.words?.programs ?? []
                onPicked: name => root.words.addProgram(name)
            }
        }

        Group {
            visible: Later.offered
            title: Tr.tr("Switch off later")
            icon: "power"
            about: Tr.tr("Shut down or sleep at a time, or when a film or a program ends")
            value: Later.status
            open: Later.on

            ChipRow {
                label: Tr.tr("What it does")
                choices: Later.actions
                value: Later.what
                onPicked: what => Later.chooseWhat(what)
            }

            ChipRow {
                label: Later.on ? Later.status : Tr.tr("When")
                subtext: Tr.tr("In the last minute any key stops it")
                fallbackText: Later.status
                choices: Later.choices()
                value: Later.chosen
                onPicked: when => Later.choose(when)
            }

            TextFieldRow {
                id: laterAt

                property string refused

                validate: time => time === "" || time !== laterAt.refused
                errorText: Tr.tr("A time such as %1").arg(laterAt.placeholderText)
                smallField: true
                label: Tr.tr("At a time")
                subtext: Tr.tr("Today or tomorrow, such as 23:30, then Enter")
                placeholderText: "23:30"
                maximumLength: 5
                onAccepted: time => {
                    laterAt.refused = Later.chooseTime(time) ? "" : time;
                    if (laterAt.refused === "")
                        laterAt.clear();
                }
            }
        }

        Group {
            visible: Power.awakeReasons.length > 0
            title: Tr.tr("Kept awake by")

            Repeater {
                model: root.words?.holders ?? []

                InfoRow {
                    required property var modelData

                    label: modelData.text
                    subtext: modelData.sub
                    actions: modelData.act ? [{ text: modelData.act, run: modelData.run }] : []
                }
            }
        }
    }
}
