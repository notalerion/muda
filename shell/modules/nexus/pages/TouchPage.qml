// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import qs.modules.nexus
import qs.modules.nexus.common

PageBase {
    id: root

    readonly property var touch: SettingsKit.services?.touch ?? null
    readonly property var actions: (root.touch?.actions ?? []).map(a => ({ text: Tr.tr(a.name), value: a.id }))

    title: Tr.tr("Swipes & hot corners")

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        Group {
            first: true
            title: Tr.tr("Swipes on the touchpad")

            Repeater {
                model: [
                    { id: "3up", title: Tr.tr("Three fingers up") },
                    { id: "3down", title: Tr.tr("Three fingers down") },
                    { id: "4up", title: Tr.tr("Four fingers up") },
                    { id: "4down", title: Tr.tr("Four fingers down") }
                ]

                ChoiceRow {
                    required property var modelData

                    label: modelData.title
                    choices: root.actions
                    value: root.touch?.swipes[modelData.id] ?? "none"
                    onPicked: value => root.touch.setSwipe(modelData.id, value)
                }
            }
        }

        NoteText {
            text: Tr.tr("Left and right are on the page Touchpad.")
        }

        Group {
            title: Tr.tr("Hot corners")

            Repeater {
                model: [
                    { id: "topleft", title: Tr.tr("Upper left") },
                    { id: "topright", title: Tr.tr("Upper right") },
                    { id: "bottomleft", title: Tr.tr("Lower left") },
                    { id: "bottomright", title: Tr.tr("Lower right") }
                ]

                ChoiceRow {
                    required property var modelData

                    label: modelData.title
                    choices: root.actions
                    value: root.touch?.corners[modelData.id] ?? "none"
                    onPicked: value => root.touch.setCorner(modelData.id, value)
                }
            }

            ChoiceRow {
                icon: "mouse"
                label: Tr.tr("The mouse stays there for")
                choices: [{ text: Tr.tr("a moment"), value: 100 }, { text: Tr.tr("a third of a second"), value: 300 }, { text: Tr.tr("almost a second"), value: 800 }]
                value: root.touch?.wait ?? 300
                onPicked: value => root.touch.save({ wait: value })
            }
        }
    }
}
