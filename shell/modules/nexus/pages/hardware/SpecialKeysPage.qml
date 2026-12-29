// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import qs.components
import qs.modules.nexus
import qs.modules.nexus.common

// What each special key does. A click on a key leads to its choices, in the same page
PageBase {
    id: root

    readonly property var dk: SettingsKit.services?.deviceKeys ?? null
    readonly property var layouts: SettingsKit.services?.layouts ?? null
    readonly property var key: root.dk?.editedKey ?? null
    readonly property var heard: root.dk?.heard ?? null
    property string board: "all"

    title: Tr.tr("Special keys")
    isSubPage: true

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

        // Gets the pressed key while one is waited for
        Item {
            id: ear

            readonly property bool open: (root.dk?.learning ?? "") !== ""

            onOpenChanged: {
                if (open)
                    forceActiveFocus();
            }
            Keys.onPressed: event => event.accepted = root.dk.pressed(event)
        }

        NoteText {
            bad: true
            text: root.dk?.error ?? ""
        }

        // --- All keys

        SectionHeader {
            first: true
            visible: !root.key
            text: Tr.tr("Keyboard")
        }
        ChoiceRow {
            visible: !root.key && (root.dk?.boards.length ?? 0) > 0
            first: true
            label: Tr.tr("Keys of")
            choices: root.dk?.places ?? []
            value: root.board
            onPicked: value => root.board = value
        }
        // In a loader: its popup belongs to the page and would show without the row
        Loader {
            Layout.fillWidth: true
            active: !root.key && root.board !== "all"
            visible: active
            sourceComponent: PickRow {
                page: root
                icon: "language"
                label: Tr.tr("Layout of this keyboard")
                choices: [{ text: Tr.tr("As the system"), value: "" }, ...(root.layouts?.all ?? []).map(l => ({ text: l.name, value: `${l.layout}:${l.variant}` }))]
                value: {
                    const own = root.dk?.ownLayouts[root.board];
                    return own ? `${own.layout}:${own.variant}` : "";
                }
                onPicked: value => root.dk.setLayout(root.board, ...(value ? value.split(":") : ["", ""]))
            }
        }
        ToggleRow {
            visible: !root.key && root.board === "all"
            text: Tr.tr("Ready-made jobs")
            subtext: Tr.tr("What the maker's keys do when you chose nothing")
            checked: root.dk?.presets ?? true
            onToggled: root.dk.setPresets(checked)
        }
        RowButton {
            visible: !root.key
            last: !nameRow.visible
            icon: root.dk?.learning ? "hourglass_top" : "add"
            text: root.dk?.learning ? Tr.tr("Press the key now") : Tr.tr("Find a key")
            subtext: root.dk?.learning ? Tr.tr("Escape to stop") : root.dk?.silent ? Tr.tr("Nothing arrived. The keyboard or the computer uses this key itself") : Tr.tr("Press it, and give it a job")
            onClicked: root.dk.learning ? root.dk.forget() : root.dk.learn("key")
        }
        TextFieldRow {
            id: nameRow

            visible: !root.key && root.heard !== null && !root.heard.known
            last: true
            label: (root.heard?.board ?? "all") === "all" ? Tr.tr("New key") : Tr.tr("New key on %1").arg(root.dk.boardName(root.heard.board))
            subtext: Tr.tr("What is written on it? Then Enter")
            field.onAccepted: {
                root.dk.adopt(field.text);
                field.clear();
            }
            onVisibleChanged: {
                if (visible)
                    field.forceActiveFocus();
            }
        }

        Connections {
            target: root.dk

            function onHeardChanged(): void {
                if (root.dk.heard?.known)
                    root.dk.adopt("");
            }
        }

        Repeater {
            model: root.key ? [] : root.dk?.sections(root.board) ?? []

            ColumnLayout {
                id: group

                required property var modelData

                Layout.fillWidth: true
                spacing: Tokens.spacing.extraSmall / 2

                SectionHeader {
                    text: group.modelData.title
                }
                Repeater {
                    model: group.modelData.keys

                    RowButton {
                        required property var modelData
                        required property int index

                        first: index === 0
                        last: index === group.modelData.keys.length - 1
                        disabled: modelData.by === "kernel"
                        icon: modelData.chosen ? "edit" : modelData.by === "kernel" ? "lock" : "keyboard"
                        text: modelData.name
                        subtext: [root.dk.describe(modelData.job), root.dk.note(modelData)].filter(Boolean).join("\n")
                        onClicked: root.dk.edit(modelData.board, modelData.code)
                    }
                }
            }
        }
        NoteText {
            visible: !root.key && root.board !== "all" && (root.dk?.of(root.board).length ?? 0) === 0
            text: Tr.tr("Its keys do the same as on every keyboard. Find a key to give it another job here alone.")
        }

        // --- One key

        SectionHeader {
            first: true
            visible: root.key !== null
            text: root.key?.name ?? ""
        }
        RowButton {
            visible: root.key !== null
            first: true
            icon: "arrow_back"
            text: Tr.tr("All keys")
            subtext: [Tr.tr("Now: %1").arg(root.dk?.describe(root.key?.job) ?? ""), root.key ? root.dk.note(root.key) : ""].filter(Boolean).join("\n")
            onClicked: root.dk.close()
        }
        ChoiceRow {
            visible: root.key !== null && (root.dk?.boards.length ?? 0) > 1
            label: Tr.tr("Where")
            subtext: Tr.tr("The same key can do something else on another keyboard")
            choices: root.dk?.places ?? []
            value: root.key?.board
            onPicked: value => root.dk.edit(value, root.key.code)
        }
        ChoiceRow {
            visible: root.key !== null
            label: Tr.tr("This key should")
            fallbackText: Tr.tr("Choose")
            choices: (root.dk?.kinds ?? []).map(k => ({ text: k.name, value: k.id }))
            value: root.dk?.kind
            onPicked: value => root.dk.setKind(value)
        }

        Repeater {
            model: root.dk?.several ? root.dk.steps : []

            RowButton {
                required property var modelData
                required property int index

                icon: "remove"
                text: `${index + 1}. ${root.dk.describe(modelData)}`
                subtext: Tr.tr("Click to take it out")
                onClicked: root.dk.setSteps(root.dk.steps.filter((s, i) => i !== index))
            }
        }
        ChoiceRow {
            visible: root.key !== null && (root.dk?.several ?? false)
            label: Tr.tr("Then")
            fallbackText: Tr.tr("Add")
            choices: [...(root.dk?.kinds ?? []).filter(k => k.id !== "macro" && k.id !== "nothing").map(k => ({ text: k.name, value: k.id })), { text: Tr.tr("Wait a moment"), value: "wait" }]
            value: root.dk?.stepKind
            onPicked: value => value === "wait" ? root.dk.choose({ do: "wait", ms: 300 }) : root.dk.stepKind = value
        }

        Loader {
            Layout.fillWidth: true
            active: root.key !== null && root.dk?.asked === "action"
            visible: active
            sourceComponent: PickRow {
                page: root
                label: Tr.tr("What")
                fallbackText: Tr.tr("Choose")
                choices: (root.dk?.actions ?? []).map(a => ({ text: `${a.group}: ${a.name}`, value: a.id }))
                value: root.dk?.several ? "" : root.key?.job?.id ?? ""
                onPicked: value => root.dk.choose({ do: "action", id: value })
            }
        }
        Loader {
            Layout.fillWidth: true
            active: root.key !== null && root.dk?.asked === "program"
            visible: active
            sourceComponent: PickRow {
                page: root
                label: Tr.tr("Program")
                fallbackText: Tr.tr("Choose")
                choices: (root.dk?.programs ?? []).map(p => ({ text: p.name, value: p.id }))
                value: root.dk?.several ? "" : root.key?.job?.app ?? ""
                onPicked: value => root.dk.choose({ do: "program", app: value, name: root.dk.programs.find(p => p.id === value)?.name ?? "" })
            }
        }
        RowButton {
            visible: root.key !== null && root.dk?.asked === "keys"
            icon: "keyboard_command_key"
            text: root.dk?.learning ? Tr.tr("Press the shortcut now") : Tr.tr("Record the shortcut")
            subtext: root.dk?.learning ? Tr.tr("Escape to stop") : root.key?.job?.keys ?? ""
            onClicked: root.dk.learning ? root.dk.forget() : root.dk.learn("shortcut")
        }
        TextFieldRow {
            visible: root.key !== null && root.dk?.asked === "text"
            label: Tr.tr("Text")
            subtext: Tr.tr("It is kept as you see it: no passwords. Then Enter")
            value: root.dk?.several ? "" : root.key?.job?.text ?? ""
            field.onAccepted: {
                if (field.text !== "")
                    root.dk.choose({ do: "text", text: field.text });
            }
        }
        RowButton {
            visible: root.key !== null
            last: !removeRow.visible
            disabled: !(root.key?.chosen ?? false)
            icon: "undo"
            text: Tr.tr("As it was")
            subtext: Tr.tr("Forget your choice for this key")
            onClicked: {
                root.dk.reset(root.key.board, root.key.code);
                root.dk.close();
            }
        }
        RowButton {
            id: removeRow

            visible: root.key?.own ?? false
            last: true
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
