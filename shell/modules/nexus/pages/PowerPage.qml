// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import qs.services
import qs.modules.nexus
import qs.modules.nexus.common
import qs.pieces

RowsPage {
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
        root.charge?.refresh();
        root.use?.refresh();
    }

    Reads {
        of: Power
        by: "holdReasons"
    }

    Group {
        first: true
        visible: Power.hasBattery

        LevelRow {
            label: Tr.tr("Battery")
            value: `${Power.batteryPercent}%  ·  ${root.batteryText}`
            headline: `${Power.batteryPercent}%`
            detail: root.batteryText
            sign: root.power?.charging ? "battery-charge" : Power.batteryPercent >= 95 ? "battery-full" : `battery-${Math.floor(Power.batteryPercent / 10)}`
            level: Power.batteryPercent / 100
            bad: Power.batteryPercent <= 20
        }

        RowTable {
            table: [{ each: () => root.charge?.ages, row: age => ({ text: age.title, about: age.meaning, value: age.cycles }) }]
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

        RowTable {
            table: [
                { text: Tr.tr("What used the battery"), choices: () => root.use?.spans ?? [], get: () => root.use?.span ?? null, set: value => root.use.span = value },
                { each: () => root.use?.programs, row: program => ({ text: program.name, value: program.text, icon: program.sign, picture: program.picture }) },
                { note: () => root.use?.note ?? "" },
                { text: Tr.tr("Clear battery usage"), sure: Tr.tr("Press again to clear it"), shown: () => root.use?.empty === false, run: () => root.use.clear() }
            ]
        }
    }

    SettingRows {
        visible: Power.hasBattery && Boolean(root.charge?.way)
        title: Tr.tr("Charging")
        table: [
            {
                icon: "battery", text: Tr.tr("Charge limit"), shown: () => root.charge?.available,
                about: () => root.charge?.once ? Tr.tr("Charging to 100% this time, then back to the limit") : root.charge?.resting ? Tr.tr("Plugged in, not charging: the limit is reached") : Tr.tr("Lasts longer when it is not kept full: 80% is balanced, 60% for one that is always plugged in"),
                choices: () => (root.charge?.choices ?? []).map(n => ({ text: n === 100 ? Tr.tr("Off") : n === 0 ? Tr.tr("Limit chosen by the system") : `${n}%`, value: n })),
                otherwise: () => `${root.charge?.limit ?? 100}%`,
                get: () => root.charge?.limit, set: value => root.charge.setLimit(value)
            },
            {
                icon: "battery", text: Tr.tr("Charge to 100% once"), about: Tr.tr("Back to the limit when it is full or unplugged"),
                shown: () => root.charge?.once || root.charge?.limited && root.charge.pluggedIn,
                get: () => root.charge?.once, set: on => on ? root.charge.fullOnce() : root.charge.restore()
            },
            { note: () => root.charge?.way === "missing" ? Tr.tr("This battery can stop charging at a limit, but no program here can set it. The package asusctl does it on ASUS laptops.") : "" }
        ]
    }

    SettingRows {
        visible: Boolean(root.power?.hasProfiles)
        title: Tr.tr("Power mode")
        table: [
            {
                icon: "speed", text: Tr.tr("Mode"), about: Tr.tr("Less power or more speed"),
                choices: () => root.words?.modes ?? [], get: () => root.power?.profile, set: value => root.power.setProfile(value)
            }
        ]
    }

    Repeater {
        model: Power.hasBattery ? ["ac", "battery"] : ["ac"]

        ColumnLayout {
            id: source

            required property string modelData
            readonly property string where: !Power.hasBattery ? "" : source.modelData === "ac" ? Tr.tr("Plugged in") : Tr.tr("On battery")
            readonly property var plan: Power.plans[source.modelData]

            function keep(key: string, value: var): void {
                Power.setPlan(source.modelData, key, value);
            }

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
                    onPicked: (key, seconds) => source.keep(key, seconds)
                }

                RowTable {
                    values: source.plan
                    keep: source.keep
                    table: [
                        {
                            each: () => root.oneLine ? [] : root.words?.steps,
                            row: step => ({ key: step.key, text: step.text, choices: () => root.words.times, otherwise: () => root.words.span(source.plan[step.key]) })
                        }
                    ]
                }
            }

            SettingRows {
                title: [source.where, Power.hasLid ? Tr.tr("Buttons and lid") : Tr.tr("Buttons")].filter(Boolean).join(" · ")
                icon: "button_controls"
                about: Tr.tr("Choose what happens when you interact with your device's physical controls")
                values: source.plan
                keep: source.keep
                table: [
                    {
                        each: () => root.words?.buttons,
                        row: button => ({
                            key: button.key, text: button.text, about: button.sub, above: true,
                            choices: () => root.words.actions, otherwise: () => root.words.actionText(source.plan[button.key])
                        })
                    }
                ]
            }
        }
    }

    SettingRows {
        visible: Power.hasBattery
        title: Tr.tr("Energy saver")
        icon: "battery_saver"
        about: Tr.tr("Reduce power consumption and increase battery life")
        value: Saver.on ? Tr.tr("On") : Tr.tr("Off")
        table: [
            { text: Tr.tr("Energy saver"), about: Tr.tr("60 Hz, no blur and shadows, short animations, less power"), get: () => Saver.on, set: on => Saver.set(on) },
            {
                text: Tr.tr("Turns on by itself"),
                choices: () => root.words?.saver ?? [], get: () => Power.saverBelow, set: value => Power.setSaverBelow(value), otherwise: () => `${Power.saverBelow}%`
            }
        ]
    }

    SettingRows {
        visible: Boolean(root.chargerSide?.canRemember || root.chargerSide?.canSlow)
        title: Tr.tr("Screen on battery")
        table: [
            {
                icon: "brightness", text: Tr.tr("Remember the brightness for battery and charger"), shown: () => root.chargerSide?.canRemember,
                about: () => root.chargerSide?.roomLeads ? Tr.tr("Now the light of the room sets the brightness") : Tr.tr("What you set on one side comes back there"),
                get: () => root.chargerSide?.remembers, set: on => root.chargerSide.setRemembers(on)
            },
            {
                icon: "refresh_rate", text: Tr.tr("Lower refresh rate on battery"), about: Tr.tr("Saves power, movement is less smooth"), shown: () => root.chargerSide?.canSlow,
                get: () => root.chargerSide?.slower, set: on => root.chargerSide.setSlower(on)
            }
        ]
    }

    SettingRows {
        visible: Power.hasBattery
        title: Tr.tr("Backup power")
        icon: "battery"
        about: Reserve.on ? Reserve.leftText : Tr.tr("When the battery shows 0%, a part kept back gives you time to save your work")
        value: Reserve.enabled ? Tr.tr("On") : Tr.tr("Off")
        table: [
            {
                text: Tr.tr("Keep a part of the battery back"),
                about: () => Reserve.enabled ? Tr.tr("The charge you see leaves out the last %1%. At 0% it gives you time to save your work").arg(Reserve.held) : Tr.tr("The charge you see is all there is"),
                get: () => Reserve.enabled, set: on => Reserve.setEnabled(on)
            },
            { text: Tr.tr("Show the real charge as well"), shown: () => Reserve.enabled, get: () => Reserve.showReal, set: on => Reserve.setShowReal(on) }
        ]
    }

    SettingRows {
        title: Tr.tr("Keep awake")
        icon: "coffee"
        about: Tr.tr("Keep the screen on and the device awake for a while")
        value: !Power.awake ? Tr.tr("Off") : root.words?.awakeEnd || Tr.tr("On")
        open: Power.awakeReasons.length > 0
        table: [
            { text: Tr.tr("Keep awake"), about: () => AwakeText.status, get: () => Power.awake, set: on => Power.keepAwake(on ? 0 : -1) },
            {
                text: Tr.tr("For how long"), spread: true, choices: () => AwakeText.times, otherwise: () => root.words?.awakeText ?? "",
                get: () => !Power.awakeByHand || Power.awakeUntil > 0 ? null : 0, set: minutes => Power.keepAwake(minutes)
            },
            {
                text: Tr.tr("Until a time"), about: Tr.tr("Today or tomorrow, such as 18:30, then Enter"), hint: "18:30", most: 5, small: true,
                take: time => Power.keepAwakeUntil(time), wrong: Tr.tr("A time such as %1").arg("18:30")
            },
            {
                text: Tr.tr("Keep the screen on"), about: Tr.tr("Off: it may go dark and lock while everything goes on"),
                get: () => Power.awakeScreen, set: on => Power.setAwake("screen", on)
            },
            {
                text: Tr.tr("With the lid closed too"), about: Tr.tr("Locks and goes dark, but does not sleep"), shown: () => Power.hasLid,
                get: () => Power.awakeLid, set: on => Power.setAwake("lid", on)
            },
            {
                text: Tr.tr("Ends when the battery is at"), spread: true, choices: () => root.words?.floor ?? [], shown: () => Power.hasBattery,
                get: () => Power.awakeFloor, set: level => Power.setAwake("floor", level)
            },
            {
                text: Tr.tr("While one of these runs"), about: Tr.tr("Names, with commas"), hint: "rsync, blender", get: () => Power.awakePrograms.join(", "),
                set: names => {
                    if (Power.programNames(names).join() !== Power.awakePrograms.join())
                        Power.setAwake("programs", names);
                }
            },
            {
                text: Tr.tr("Add an open program"), spread: true, choices: () => root.words?.programs ?? [], otherwise: Tr.tr("Choose"),
                shown: () => root.words?.programs.length > 0, get: () => null, set: name => root.words.addProgram(name)
            }
        ]
    }

    SettingRows {
        title: Tr.tr("Switch off later")
        icon: "power"
        about: Tr.tr("Shut down or sleep at a time, or when a film or a program ends")
        value: Later.status
        open: Later.on
        table: [
            { text: Tr.tr("What it does"), spread: true, choices: () => Later.actions, get: () => Later.what, set: what => Later.chooseWhat(what) },
            {
                text: () => Later.on ? Later.status : Tr.tr("When"), about: Tr.tr("In the last minute any key stops it"), spread: true,
                choices: () => Later.choices(), otherwise: () => Later.status, get: () => Later.chosen, set: when => Later.choose(when)
            },
            {
                text: Tr.tr("At a time"), about: Tr.tr("Today or tomorrow, such as 23:30, then Enter"), hint: "23:30", most: 5, small: true,
                take: time => Later.chooseTime(time), wrong: Tr.tr("A time such as %1").arg("23:30")
            }
        ]
    }

    SettingRows {
        visible: Power.awakeReasons.length > 0
        title: Tr.tr("Kept awake by")
        table: [{ each: () => root.words?.holders, row: by => ({ text: by.text, about: by.sub, actions: by.act ? [{ text: by.act, run: by.run }] : [] }) }]
    }
}
