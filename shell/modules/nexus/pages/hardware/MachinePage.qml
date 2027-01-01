// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import Caelestia.Config
import Caelestia.I18n
import Caelestia.Scheme
import qs.pieces
import qs.modules.nexus
import qs.modules.nexus.common
import qs.profiles.services

// Fans: mode, speed, curve. Then which devices were recognised, and how to add one
RowsPage {
    id: root

    readonly property var hw: SettingsKit.services?.hardware ?? null
    readonly property string mode: root.hw?.fans.mode ?? ""
    readonly property bool curves: root.hw?.fans.curves.includes(root.mode) ?? false
    readonly property string kind: root.curves ? root.hw.curveKind(root.mode) : ""
    readonly property bool drawn: root.curves && root.kind !== "automatic"
    property string fan: ""
    readonly property string shownFan: root.hw?.fanNames.includes(root.fan) ? root.fan : (root.hw?.fanNames[0] ?? "cpu")

    title: Tr.tr("Fans and device support")

    Reads {
        of: root.hw
        by: "watch"
    }

    NoteText {
        id: pageNote

        text: root.hw?.error ?? ""
        bad: true
    }

    Group {
        first: pageNote.text === ""

        RowTable {
            table: [
                {
                    icon: "speed", text: Tr.tr("Mode"),
                    about: () => root.hw?.fans.own ? Tr.tr("Fans and power together") : Tr.tr("The power mode of the system; the fans follow it"),
                    shown: () => (root.hw?.fans.modes.length ?? 0) > 0, choices: () => root.hw?.fanChoices,
                    get: () => root.mode, set: value => root.hw.setFanMode(value)
                },
                {
                    each: () => [...(root.hw?.fans.temps ?? []).map(t => ({ icon: "device_thermostat", name: Tr.tr(t.name), value: `${t.degrees} °C` })), ...(root.hw?.fans.fans ?? []).map(f => ({ icon: "mode_fan", name: root.hw.fanName(f.name), value: Tr.tr("%1 rpm").arg(f.rpm) }))],
                    row: one => ({ id: one.name, icon: one.icon, text: one.name, value: one.value })
                },
                { text: Tr.tr("This computer does not tell how fast its fans turn"), shown: () => (root.hw?.fans.fans.length ?? 0) === 0, value: "" },
                {
                    icon: "speed", text: () => Tr.tr("Curve in the mode %1").arg(root.hw?.modeName ?? ""), about: Tr.tr("Automatic again as soon as the desktop ends"),
                    shown: () => root.curves,
                    choices: [{ text: Tr.tr("Automatic"), value: "automatic" }, { text: Tr.tr("Cooler"), value: "cooler" }, { text: Tr.tr("My own"), value: "own" }],
                    get: () => root.kind, set: value => root.hw.setCurveKind(root.mode, value)
                },
                {
                    text: Tr.tr("Fan"),
                    shown: () => root.drawn && (root.hw?.fanNames.length ?? 0) > 1,
                    choices: () => (root.hw?.fanNames ?? []).map(f => ({ text: root.hw.fanName(f), value: f })), get: () => root.shownFan, set: value => root.fan = value
                }
            ]
        }

        ConnectedRect {
            visible: root.drawn
            useKitChrome: !SettingsKit.kit?.bareCards
            width: parent?.width ?? 0
            implicitHeight: 230 + Tokens.padding.large * 2

            FanCurve {
                anchors.fill: parent
                anchors.margins: Tokens.padding.large
                anchors.leftMargin: SettingsKit.kit?.bareCards ? 0 : Tokens.padding.large
                anchors.rightMargin: anchors.leftMargin
                hardware: root.hw
                points: root.curves ? root.hw.curve(root.mode, root.shownFan) : []
                ink: SettingsKit.colorValue("fg", Colours.palette.onSurface)
                soft: SettingsKit.colorValue("subfg", Colours.palette.outline)
                grid: Qt.alpha(soft, 0.25)
                accent: SettingsKit.colorValue("markColor", SettingsKit.colorValue("accent", Colours.palette.primary))
                back: SettingsKit.colorValue("bg", Colours.palette.surfaceContainer)
                font: SettingsKit.active ? Qt.font({ family: SettingsKit.kit.monoFont ?? SettingsKit.kit.fontFamily, pixelSize: 11 }) : Tokens.font.label.small
                onMoved: points => root.hw.setCurve(root.mode, root.shownFan, points)
            }
        }
    }

    NoteText {
        text: root.drawn ? Tr.tr("The grey part is not possible: there the computer would get too hot.") : ""
    }

    SettingRows {
        title: Tr.tr("Recognised devices")
        table: [
            {
                each: () => root.hw?.drivers,
                row: one => ({
                    icon: one.level === "generic" ? "computer" : "verified", text: one.name, about: one.note,
                    value: one.source === "user" ? Tr.tr("Yours") : one.tried || one.level === "generic" ? "" : Tr.tr("Not tried yet")
                })
            },
            {
                text: Tr.tr("The system hides which model this is"), about: Tr.tr("Say it here, and its keys and lights are complete"),
                shown: () => (root.hw?.machine.models?.length ?? 0) > 0, choices: () => (root.hw?.machine.models ?? []).map(m => ({ text: m.name, value: m.id })),
                otherwise: Tr.tr("Choose"),
                get: () => null, set: value => root.hw.useModel(value)
            }
        ]
    }

    SettingRows {
        title: Tr.tr("My device is not here")
        table: [
            { icon: "add", text: Tr.tr("Add it"), about: Tr.tr("Looks at this computer and writes a file for it"), off: () => root.hw?.asking ?? true, run: () => root.hw.addDevice() },
            { icon: "fact_check", text: Tr.tr("Check my file"), about: Tr.tr("Says in words what is wrong"), off: () => root.hw?.asking ?? true, run: () => root.hw.checkDevice() },
            {
                icon: "share", text: Tr.tr("Share it"), about: Tr.tr("One file without names or serial numbers, so that others have it too"),
                off: () => root.hw?.asking ?? true, run: () => root.hw.shareDevice()
            },
            { icon: "open_in_new", text: Tr.tr("Open the file"), shown: () => Boolean(root.hw?.answer?.path), run: () => root.hw.openFile(root.hw.answer.path) }
        ]
    }

    NoteText {
        text: root.hw?.answer?.text ?? ""
        bad: root.hw?.answer?.ok === false
    }
}
