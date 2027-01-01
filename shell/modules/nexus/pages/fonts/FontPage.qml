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

// One font: a text in it, what it says about itself, removing it
PageBase {
    id: root

    readonly property var fonts: SettingsKit.services?.fonts ?? null
    readonly property var faces: root.fonts?.details?.faces ?? []
    property int chosen: 0
    property int size: 28
    readonly property var face: root.faces[root.chosen] ?? null
    readonly property int oneLine: 48
    readonly property var facts: [[Tr.tr("Full name"), root.face?.full], [Tr.tr("Version"), root.face?.version], [Tr.tr("Maker"), root.face?.maker], [Tr.tr("Designer"), root.face?.designer], [Tr.tr("Copyright"), root.face?.copyright], [Tr.tr("Licence"), root.face?.license], [Tr.tr("File"), root.face?.file]].filter(f => f[1])
    property string words
    readonly property bool own: root.faces.some(f => f.own)

    title: root.fonts?.opened ?? ""
    isSubPage: true

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        Group {
            first: true

            ConnectedRect {
                useKitChrome: true
                width: parent?.width ?? 0
                implicitHeight: sample.implicitHeight + Tokens.padding.extraLarge * 2

                FontSample {
                    id: sample

                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.margins: Tokens.padding.extraLarge
                    family: root.fonts?.opened ?? ""
                    file: root.face?.file ?? ""
                    font.styleName: root.face?.style ?? ""
                    font.pointSize: root.size
                    wrapMode: Text.Wrap
                    maximumLineCount: 4
                    text: root.words || Tr.tr("The quick brown fox jumps over the lazy dog")
                }
            }

            TextFieldRow {
                label: Tr.tr("Your own text")
                maximumLength: 200
                onValueEdited: value => root.words = value
            }

            SliderRow {
                icon: "format_size"
                label: Tr.tr("Size")
                valueLabel: String(root.size)
                value: (root.size - 8) / 64
                onMoved: v => root.size = Math.round(8 + v * 64)
            }
        }

        Group {
            title: Tr.tr("Details")

            PickRow {
                page: root
                enabled: root.faces.length > 1
                icon: "format_bold"
                label: Tr.tr("Style")
                choices: root.faces.map((f, i) => ({ text: f.style, value: i }))
                value: root.chosen
                fallbackText: root.fonts?.details ? "" : Tr.tr("One moment...")
                onPicked: value => root.chosen = value
            }

            Repeater {
                model: root.facts.filter(f => f[1].length <= root.oneLine)

                InfoRow {
                    required property var modelData

                    label: modelData[0]
                    value: modelData[1]
                }
            }

            NoteText {
                text: root.facts.filter(f => f[1].length > root.oneLine).map(f => `${f[0]}: ${f[1]}`).join("\n")
                textFormat: Text.PlainText
            }

            ConfirmRow {
                action: Tr.tr("Remove this font")
                question: Tr.tr("Press again to remove it")
                subtext: root.own ? Tr.tr("Its files go to the bin") : Tr.tr("It belongs to the system")
                disabled: !root.own || root.fonts.busy
                onConfirmed: root.fonts.remove(root.fonts.opened, ok => {
                    if (ok)
                        root.nState.closeSubPage();
                })
            }
        }

        NoteText {
            bad: true
            text: root.fonts?.error ?? ""
        }
    }
}
