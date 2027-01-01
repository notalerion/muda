// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import Caelestia.Scheme
import qs.pieces
import qs.components
import qs.modules.nexus
import qs.modules.nexus.common
import qs.profiles.services

// Fans: mode, speed, curve. Then which devices were recognised, and how to add one
PageBase {
    id: root

    readonly property var hw: SettingsKit.services?.hardware ?? null
    readonly property string mode: root.hw?.fans.mode ?? ""
    readonly property bool curves: root.hw?.fans.curves.includes(root.mode) ?? false
    readonly property string kind: root.curves ? root.hw.curveKind(root.mode) : ""
    readonly property bool drawn: root.curves && root.kind !== "automatic"
    property string fan: ""
    readonly property string shownFan: root.hw?.fanNames.includes(root.fan) ? root.fan : (root.hw?.fanNames[0] ?? "cpu")

    title: Tr.tr("Fans and device support")
    isSubPage: true

    Component.onCompleted: root.hw?.watch(true)
    Component.onDestruction: root.hw?.watch(false)

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        NoteText {
            id: pageNote

            text: root.hw?.error ?? ""
            bad: true
        }

        Group {
            first: pageNote.text === ""

            ChoiceRow {
                visible: (root.hw?.fans.modes.length ?? 0) > 0
                icon: "speed"
                label: Tr.tr("Mode")
                subtext: root.hw?.fans.own ? Tr.tr("Fans and power together") : Tr.tr("The power mode of the system; the fans follow it")
                choices: root.hw?.fanChoices ?? []
                value: root.mode
                onPicked: value => root.hw.setFanMode(value)
            }

            Repeater {
                model: KeyedRows {
                    objectProp: "name"
                    rows: [...(root.hw?.fans.temps ?? []).map(t => ({ icon: "device_thermostat", name: Tr.tr(t.name), value: `${t.degrees} °C` })), ...(root.hw?.fans.fans ?? []).map(f => ({ icon: "mode_fan", name: root.hw.fanName(f.name), value: Tr.tr("%1 rpm").arg(f.rpm) }))]
                }

                InfoRow {
                    required property var modelData

                    icon: modelData.icon
                    label: modelData.name
                    value: modelData.value
                }
            }

            InfoRow {
                visible: (root.hw?.fans.fans.length ?? 0) === 0
                label: Tr.tr("This computer does not tell how fast its fans turn")
            }

            ChoiceRow {
                visible: root.curves
                icon: "speed"
                label: Tr.tr("Curve in the mode %1").arg(root.hw?.modeName ?? "")
                subtext: Tr.tr("Automatic again as soon as the desktop ends")
                choices: [{ text: Tr.tr("Automatic"), value: "automatic" }, { text: Tr.tr("Cooler"), value: "cooler" }, { text: Tr.tr("My own"), value: "own" }]
                value: root.kind
                onPicked: value => root.hw.setCurveKind(root.mode, value)
            }

            ChoiceRow {
                visible: root.drawn && (root.hw?.fanNames.length ?? 0) > 1
                label: Tr.tr("Fan")
                choices: (root.hw?.fanNames ?? []).map(f => ({ text: root.hw.fanName(f), value: f }))
                value: root.shownFan
                onPicked: value => root.fan = value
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

        Group {
            title: Tr.tr("Recognised devices")

            Repeater {
                model: root.hw?.drivers ?? []

                InfoRow {
                    required property var modelData

                    icon: modelData.level === "generic" ? "computer" : "verified"
                    label: modelData.name
                    subtext: modelData.note
                    value: modelData.source === "user" ? Tr.tr("Yours") : modelData.tried || modelData.level === "generic" ? "" : Tr.tr("Not tried yet")
                }
            }

            ChoiceRow {
                visible: (root.hw?.machine.models?.length ?? 0) > 0
                label: Tr.tr("The system hides which model this is")
                subtext: Tr.tr("Say it here, and its keys and lights are complete")
                fallbackText: Tr.tr("Choose")
                choices: (root.hw?.machine.models ?? []).map(m => ({ text: m.name, value: m.id }))
                onPicked: value => root.hw.useModel(value)
            }
        }

        Group {
            title: Tr.tr("My device is not here")

            RowButton {
                icon: "add"
                text: Tr.tr("Add it")
                subtext: Tr.tr("Looks at this computer and writes a file for it")
                disabled: root.hw?.asking ?? true
                onClicked: root.hw.addDevice()
            }

            RowButton {
                icon: "fact_check"
                text: Tr.tr("Check my file")
                subtext: Tr.tr("Says in words what is wrong")
                disabled: root.hw?.asking ?? true
                onClicked: root.hw.checkDevice()
            }

            RowButton {
                icon: "share"
                text: Tr.tr("Share it")
                subtext: Tr.tr("One file without names or serial numbers, so that others have it too")
                disabled: root.hw?.asking ?? true
                onClicked: root.hw.shareDevice()
            }

            RowButton {
                visible: Boolean(root.hw?.answer?.path)
                icon: "open_in_new"
                text: Tr.tr("Open the file")
                onClicked: root.hw.openFile(root.hw.answer.path)
            }
        }

        NoteText {
            text: root.hw?.answer?.text ?? ""
            bad: root.hw?.answer?.ok === false
        }
    }
}
