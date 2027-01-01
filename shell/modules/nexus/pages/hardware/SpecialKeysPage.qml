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

    readonly property var dk: SettingsKit.services?.deviceKeys ?? null
    readonly property var layouts: SettingsKit.services?.layouts ?? null
    readonly property var key: root.dk?.editedKey ?? null
    readonly property var heard: root.dk?.heard ?? null
    readonly property bool waiting: (root.dk?.learning ?? "") !== ""
    readonly property bool several: root.dk?.several ?? false
    readonly property string asked: root.key ? root.dk.asked : ""
    property string board: "all"

    title: Tr.tr("Special keys")
    isSubPage: true

    onHeardChanged: {
        if (root.heard?.known)
            root.dk.adopt("");
    }
    onWaitingChanged: {
        if (root.waiting)
            ear.forceActiveFocus();
    }
    Component.onCompleted: {
        root.dk?.refresh();
        root.layouts?.load();
    }
    Component.onDestruction: root.dk?.close()

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        Item {
            id: ear

            Keys.onShortcutOverride: event => event.accepted = root.dk.learning !== ""
            Keys.onPressed: event => event.accepted = root.dk.pressed(event)
        }

        NoteText {
            id: pageNote

            bad: true
            text: root.dk?.error ?? ""
        }

        Group {
            first: pageNote.text === ""
            visible: root.key === null
            title: Tr.tr("Keyboard")

            ChoiceRow {
                visible: (root.dk?.boards.length ?? 0) > 0
                icon: "keyboard"
                label: Tr.tr("Keys of")
                choices: root.dk?.places ?? []
                value: root.board
                onPicked: value => root.board = value
            }

            Repeater {
                model: root.key === null && root.board !== "all" ? 1 : 0

                PickRow {
                    page: root
                    icon: "language"
                    label: Tr.tr("Layout of this keyboard")
                    choices: [{ text: Tr.tr("As the system"), value: "" }, ...(root.dk?.layoutChoices ?? [])]
                    value: root.dk?.layoutOf(root.board) ?? ""
                    onPicked: value => root.dk.setLayout(root.board, value)
                }
            }

            ToggleRow {
                visible: root.board === "all"
                icon.name: "keyboard"
                text: Tr.tr("Ready-made jobs")
                subtext: Tr.tr("What the maker's keys do when you chose nothing")
                checked: root.dk?.presets ?? true
                onToggled: root.dk.setPresets(checked)
            }

            RowButton {
                icon: root.waiting ? "hourglass_top" : "add"
                text: root.waiting ? Tr.tr("Press the key now") : Tr.tr("Find a key")
                subtext: root.waiting ? Tr.tr("Escape to stop") : root.dk?.silent ? Tr.tr("Nothing arrived. The keyboard or the computer uses this key itself") : Tr.tr("Press it, and give it a job")
                onClicked: root.waiting ? root.dk.forget() : root.dk.learn("key")
            }

            TextFieldRow {
                id: newName

                visible: root.heard !== null && !root.heard.known
                label: (root.heard?.board ?? "all") === "all" ? Tr.tr("New key") : Tr.tr("New key on %1").arg(root.dk.boardName(root.heard.board))
                subtext: Tr.tr("What is written on it? Then Enter")
                onVisibleChanged: {
                    if (visible)
                        newName.takeKeys();
                }
                onAccepted: name => {
                    root.dk.adopt(name);
                    newName.clear();
                }
            }
        }

        Repeater {
            model: root.key ? [] : root.dk?.sections(root.board) ?? []

            Group {
                id: section

                required property var modelData

                title: section.modelData.title

                Repeater {
                    model: section.modelData.keys

                    RowButton {
                        required property var modelData

                        disabled: modelData.by === "kernel"
                        icon: modelData.chosen ? "edit" : modelData.by === "kernel" ? "lock" : "keyboard"
                        text: modelData.name
                        subtext: root.dk.facts(modelData).join("\n")
                        onClicked: root.dk.edit(modelData.board, modelData.code)
                    }
                }
            }
        }

        NoteText {
            text: !root.key && root.board !== "all" && (root.dk?.of(root.board).length ?? 0) === 0 ? Tr.tr("Its keys do the same as on every keyboard. Find a key to give it another job here alone.") : ""
        }

        Group {
            first: true
            visible: root.key !== null
            title: root.key?.name ?? ""

            RowButton {
                icon: "arrow_back"
                text: Tr.tr("All keys")
                subtext: root.key ? [Tr.tr("Now: %1").arg(root.dk.describe(root.key.job)), root.dk.note(root.key)].filter(Boolean).join("\n") : ""
                onClicked: root.dk.close()
            }

            ChoiceRow {
                visible: (root.dk?.boards.length ?? 0) > 1
                label: Tr.tr("Where")
                subtext: Tr.tr("The same key can do something else on another keyboard")
                choices: root.dk?.places ?? []
                value: root.key?.board
                onPicked: value => root.dk.edit(value, root.key.code)
            }

            ChoiceRow {
                label: Tr.tr("This key should")
                fallbackText: Tr.tr("Choose")
                choices: root.dk?.kindChoices ?? []
                value: root.dk?.kind
                onPicked: value => root.dk.setKind(value)
            }

            Repeater {
                model: root.several ? root.dk.steps : []

                InfoRow {
                    id: step

                    required property var modelData
                    required property int index

                    label: `${step.index + 1}. ${root.dk.describe(step.modelData)}`
                    actions: [{ text: Tr.tr("Remove"), run: () => root.dk.dropStep(step.index) }]
                }
            }

            ChoiceRow {
                visible: root.several
                label: Tr.tr("Then")
                fallbackText: Tr.tr("Add")
                choices: root.dk?.stepChoices ?? []
                value: root.dk?.stepKind
                onPicked: value => root.dk.chooseStep(value)
            }

            Repeater {
                model: root.asked === "action" ? 1 : 0

                PickRow {
                    page: root
                    label: Tr.tr("What")
                    fallbackText: Tr.tr("Choose")
                    choices: root.dk?.actionChoices ?? []
                    value: root.several ? "" : root.key?.job?.id ?? ""
                    onPicked: value => root.dk.chooseAction(value)
                }
            }

            Repeater {
                model: root.asked === "program" ? 1 : 0

                PickRow {
                    page: root
                    label: Tr.tr("Program")
                    fallbackText: Tr.tr("Choose")
                    choices: root.dk?.programChoices ?? []
                    value: root.several ? "" : root.key?.job?.app ?? ""
                    onPicked: value => root.dk.chooseProgram(value)
                }
            }

            RowButton {
                visible: root.asked === "keys"
                icon: "keyboard_command_key"
                text: root.waiting ? Tr.tr("Press the shortcut now") : Tr.tr("Record the shortcut")
                subtext: root.waiting ? Tr.tr("Escape to stop") : root.key?.job?.keys ?? ""
                onClicked: root.waiting ? root.dk.forget() : root.dk.learn("shortcut")
            }

            TextFieldRow {
                visible: root.asked === "text"
                label: Tr.tr("Text")
                subtext: Tr.tr("It is kept as you see it: no passwords. Then Enter")
                value: root.several ? "" : root.key?.job?.text ?? ""
                onAccepted: text => {
                    if (text !== "")
                        root.dk.choose({ do: "text", text });
                }
            }

            RowButton {
                disabled: !(root.key?.chosen ?? false)
                icon: "undo"
                text: Tr.tr("As it was")
                subtext: Tr.tr("Forget your choice for this key")
                onClicked: root.dk.undoEdited()
            }

            RowButton {
                visible: root.key?.own ?? false
                icon: "delete"
                text: Tr.tr("Remove this key")
                subtext: Tr.tr("From the list, the keyboard keeps it")
                onClicked: {
                    const { board, code } = root.key;
                    root.dk.close();
                    root.dk.remove(board, code);
                }
            }
        }
    }
}
