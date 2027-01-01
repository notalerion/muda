// SPDX-License-Identifier: GPL-3.0-or-later
// From: settings/pages/ControllerPage.qml of the style nothing
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import Caelestia.Scheme
import qs.pieces
import qs.modules.nexus
import qs.modules.nexus.common

PageBase {
    id: root

    readonly property var game: test.game
    readonly property var pads: test.pads
    readonly property var pad: test.pad
    readonly property string mono: SettingsKit.kit?.monoFont ?? ""
    readonly property string plain: SettingsKit.kit?.fontFamily ?? ""
    readonly property bool bare: Boolean(SettingsKit.kit?.bareCards)

    function facts(pad: var): string {
        const charge = pad.battery < 0 ? "" : pad.charging ? Tr.tr("%1% (charging)").arg(pad.battery) : Tr.tr("Battery: %1%").arg(pad.battery);
        return [({ usb: "USB", bluetooth: "Bluetooth" })[pad.bus] ?? "", charge, pad.usable ? "" : Tr.tr("This account may not read the controller.")].filter(Boolean).join("  ·  ");
    }

    title: Tr.tr("Game controllers")
    isSubPage: true

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        Group {
            first: true

            InfoRow {
                visible: root.pads.length === 0
                label: Tr.tr("No controller found")
                subtext: Tr.tr("Plug one in, or connect it under Bluetooth.")
            }

            Repeater {
                model: root.pads

                InfoRow {
                    id: row

                    required property var modelData

                    icon: "sports_esports"
                    label: row.modelData.name
                    subtext: root.facts(row.modelData)
                    actions: [
                        ...(root.pads.length > 1 ? [{ text: Tr.tr("Test"), off: root.game.shown === row.modelData.id, run: () => root.game.watch(row.modelData.id) }] : []),
                        ...(row.modelData.rumble ? [{ text: Tr.tr("Vibrate"), off: root.game.shaking, run: () => root.game.shake(row.modelData.id) }] : [])
                    ]
                }
            }
        }

        Group {
            visible: root.pad !== null
            title: Tr.tr("Test")

            NoteText {
                text: Tr.tr("Move the sticks and press the buttons: each one lights up here.")
            }

            NoteText {
                text: `${Tr.tr("Vibration")}: ${root.pad?.rumble ? Tr.tr("First the strong motor, then the weak one") : Tr.tr("This controller has none, or its driver does not offer it")}`
            }

            ConnectedRect {
                useKitChrome: !root.bare
                width: parent?.width ?? 0
                implicitHeight: test.implicitHeight + Tokens.padding.extraLarge * 2

                PadTest {
                    id: test

                    x: root.bare ? 0 : Tokens.padding.extraLarge
                    y: Tokens.padding.extraLarge
                    services: SettingsKit.services
                    tr: text => Tr.tr(text)
                    nameFont: root.mono === "" ? root.plain === "" ? Tokens.font.label.small : Qt.font({ family: root.plain, pixelSize: 12 }) : Qt.font({ family: root.mono, pixelSize: 12, letterSpacing: 1.68, capitalization: Font.AllUppercase })
                    keyFont: root.mono === "" ? root.plain === "" ? Tokens.font.body.small : Qt.font({ family: root.plain, pixelSize: 14 }) : test.nameFont
                    fg: SettingsKit.colorValue("fg", Colours.palette.onSecondaryContainer)
                    soft: SettingsKit.colorValue("subfg", Colours.palette.onSurfaceVariant)
                    accent: SettingsKit.colorValue("accent", Colours.palette.primary)
                    lit: SettingsKit.colorValue("markColor", Colours.palette.primary)
                    litInk: SettingsKit.colorValue("markInk", Colours.palette.onPrimary)
                    face: SettingsKit.colorValue("tile", SettingsKit.colorValue("inputBg", Colours.palette.secondaryContainer))
                    line: root.bare ? "transparent" : SettingsKit.colorValue("switchOffBorder", "transparent")
                    keyRadius: SettingsKit.active && !root.bare ? 4 : 16
                    gauge: LevelBar {
                        implicitWidth: 220
                        implicitHeight: 24
                    }
                }
            }
        }

        NoteText {
            bad: true
            text: root.game?.error ?? ""
        }
    }
}
