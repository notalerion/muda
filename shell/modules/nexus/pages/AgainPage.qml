// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import qs.modules.nexus
import qs.modules.nexus.common

// As modules/extras/AgainBody.qml in the other styles, with the rows of this one
PageBase {
    id: root

    readonly property var again: SettingsKit.services.openAgain

    title: Tr.tr("Open again & sets")

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        ChoiceRow {
            first: true
            last: true
            z: 2 // its menu lies over the rows below
            label: Tr.tr("Open again after signing in what was open")
            subtext: root.again.mode === "ask" ? Tr.tr("A question after signing in") : root.again.mode === "always" ? Tr.tr("On the same screen, desktop and place") : Tr.tr("Nothing is remembered")
            choices: [
                { text: Tr.tr("No"), value: "off" },
                { text: Tr.tr("Ask me"), value: "ask" },
                { text: Tr.tr("Always"), value: "always" }
            ]
            value: root.again.mode
            onPicked: value => root.again.setMode(value)
        }

        NoteText {
            text: Tr.tr("Programs come back with what they keep themselves, such as tabs. Terminals come back in their folder.")
        }

        SectionHeader {
            text: Tr.tr("Sets")
        }

        NoteText {
            text: Tr.tr("Programs, places, style and quiet by one click, for Study, Work or Game.")
        }

        Repeater {
            model: root.again.sets

            ColumnLayout {
                id: set

                required property var modelData

                Layout.fillWidth: true
                Layout.bottomMargin: Tokens.spacing.medium
                spacing: Tokens.spacing.extraSmall / 2

                RowButton {
                    first: true
                    icon: "apps"
                    text: Tr.tr("Open %1").arg(set.modelData.name)
                    subtext: [...new Set(set.modelData.windows.map(w => w.class.split(".").pop()))].join(", ")
                    trailingIcon: "play_arrow"
                    onClicked: root.again.startSet(set.modelData.name)
                }

                ToggleRow {
                    text: Tr.tr("Do not disturb")
                    checked: Boolean(set.modelData.dnd)
                    onToggled: root.again.changeSet(set.modelData.name, { dnd: checked })
                }

                ToggleRow {
                    text: Tr.tr("Game mode")
                    checked: Boolean(set.modelData.gameMode)
                    onToggled: root.again.changeSet(set.modelData.name, { gameMode: checked })
                }

                ToggleRow {
                    text: Tr.tr("With its style")
                    subtext: Tr.tr("Style: %1").arg(set.modelData.style === "none" ? "Caelestia" : set.modelData.style || Tr.tr("as it is"))
                    checked: Boolean(set.modelData.style)
                    onToggled: root.again.changeSet(set.modelData.name, { style: checked ? root.again.style : "" })
                }

                ConfirmRow {
                    last: true
                    action: Tr.tr("Remove")
                    question: Tr.tr("Press again to remove %1").arg(set.modelData.name)
                    onConfirmed: root.again.removeSet(set.modelData.name)
                }
            }
        }

        TextFieldRow {
            id: name

            first: true
            label: Tr.tr("Name of a new set")
            maximumLength: 40
        }

        RowButton {
            last: true
            icon: "add"
            disabled: name.field.text.trim() === ""
            text: Tr.tr("Keep what is open now")
            onClicked: {
                root.again.keepSet(name.field.text);
                name.clear();
            }
        }

        NoteText {
            bad: true
            text: root.again.error
        }

        SectionHeader {
            text: Tr.tr("First start")
        }

        NavRow {
            first: true
            last: true
            icon: "waving_hand"
            text: Tr.tr("Ask the questions again")
            onClicked: SettingsKit.services.firstStart.show()
        }
    }
}
