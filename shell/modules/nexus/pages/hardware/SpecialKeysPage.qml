// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import Caelestia.I18n
import qs.modules.nexus
import qs.modules.nexus.common

RowsPage {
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

    SettingRows {
        first: pageNote.text === ""
        visible: root.key === null
        title: Tr.tr("Keyboard")
        page: root
        table: [
            {
                icon: "keyboard", text: Tr.tr("Keys of"),
                shown: () => (root.dk?.boards.length ?? 0) > 0, choices: () => root.dk?.places,
                get: () => root.board, set: value => root.board = value
            },
            {
                icon: "language", text: Tr.tr("Layout of this keyboard"),
                shown: () => root.key === null && root.board !== "all", long: true,
                choices: () => [{ text: Tr.tr("As the system"), value: "" }, ...(root.dk?.layoutChoices ?? [])],
                get: () => root.dk?.layoutOf(root.board) ?? "", set: value => root.dk.setLayout(root.board, value)
            },
            {
                icon: "keyboard", text: Tr.tr("Ready-made jobs"), about: Tr.tr("What the maker's keys do when you chose nothing"),
                shown: () => root.board === "all",
                get: () => root.dk?.presets ?? true, set: on => root.dk.setPresets(on)
            },
            {
                icon: () => root.waiting ? "hourglass_top" : "add", text: () => root.waiting ? Tr.tr("Press the key now") : Tr.tr("Find a key"),
                about: () => root.waiting ? Tr.tr("Escape to stop") : root.dk?.silent ? Tr.tr("Nothing arrived. The keyboard or the computer uses this key itself") : Tr.tr("Press it, and give it a job"),
                run: () => root.waiting ? root.dk.forget() : root.dk.learn("key")
            },
            {
                text: () => (root.heard?.board ?? "all") === "all" ? Tr.tr("New key") : Tr.tr("New key on %1").arg(root.dk.boardName(root.heard.board)),
                about: Tr.tr("What is written on it? Then Enter"),
                shown: () => root.heard !== null && !root.heard.known, hint: "", asks: true,
                take: name => root.dk.adopt(name)
            }
        ]
    }

    Repeater {
        model: root.key ? [] : root.dk?.sections(root.board) ?? []

        SettingRows {
            id: section

            required property var modelData

            title: section.modelData.title
            table: [
                {
                    each: () => section.modelData.keys,
                    row: one => ({
                        id: one.code, icon: one.chosen ? "edit" : one.by === "kernel" ? "lock" : "keyboard", text: one.name, about: root.dk.facts(one).join("\n"),
                        off: () => one.by === "kernel",
                        run: () => root.dk.edit(one.board, one.code)
                    })
                }
            ]
        }
    }

    NoteText {
        text: !root.key && root.board !== "all" && (root.dk?.of(root.board).length ?? 0) === 0 ? Tr.tr("Its keys do the same as on every keyboard. Find a key to give it another job here alone.") : ""
    }

    SettingRows {
        first: true
        visible: root.key !== null
        title: root.key?.name ?? ""
        page: root
        table: [
            {
                icon: "arrow_back", text: Tr.tr("All keys"),
                about: () => root.key ? [Tr.tr("Now: %1").arg(root.dk.describe(root.key.job)), root.dk.note(root.key)].filter(Boolean).join("\n") : "",
                run: () => root.dk.close()
            },
            {
                text: Tr.tr("Where"), about: Tr.tr("The same key can do something else on another keyboard"),
                shown: () => (root.dk?.boards.length ?? 0) > 1, choices: () => root.dk?.places ?? [], get: () => root.key?.board,
                set: value => root.dk.edit(value, root.key.code)
            },
            { text: Tr.tr("This key should"), choices: () => root.dk?.kindChoices ?? [], get: () => root.dk?.kind, set: value => root.dk.setKind(value), otherwise: Tr.tr("Choose") },
            {
                each: () => root.several ? root.dk.steps : [],
                row: (step, at) => ({ text: `${at + 1}. ${root.dk.describe(step)}`, actions: [{ text: Tr.tr("Remove"), run: () => root.dk.dropStep(at) }] })
            },
            {
                text: Tr.tr("Then"),
                shown: () => root.several, choices: () => root.dk?.stepChoices, otherwise: Tr.tr("Add"),
                get: () => root.dk?.stepKind, set: value => root.dk.chooseStep(value)
            },
            {
                text: Tr.tr("What"),
                shown: () => root.asked === "action", long: true, choices: () => root.dk?.actionChoices, otherwise: Tr.tr("Choose"),
                get: () => root.several ? "" : root.key?.job?.id ?? "", set: value => root.dk.chooseAction(value)
            },
            {
                text: Tr.tr("Program"),
                shown: () => root.asked === "program", long: true, choices: () => root.dk?.programChoices, otherwise: Tr.tr("Choose"),
                get: () => root.several ? "" : root.key?.job?.app ?? "", set: value => root.dk.chooseProgram(value)
            },
            {
                icon: "keyboard_command_key", text: () => root.waiting ? Tr.tr("Press the shortcut now") : Tr.tr("Record the shortcut"),
                about: () => root.waiting ? Tr.tr("Escape to stop") : root.key?.job?.keys,
                shown: () => root.asked === "keys",
                run: () => root.waiting ? root.dk.forget() : root.dk.learn("shortcut")
            },
            {
                text: Tr.tr("Text"), about: Tr.tr("It is kept as you see it: no passwords. Then Enter"),
                shown: () => root.asked === "text", hint: "",
                get: () => root.several ? "" : root.key?.job?.text ?? "",
                take: text => {
                    if (text !== "")
                        root.dk.choose({ do: "text", text });
                }
            },
            {
                icon: "undo", text: Tr.tr("As it was"), about: Tr.tr("Forget your choice for this key"),
                off: () => !(root.key?.chosen ?? false),
                run: () => root.dk.undoEdited()
            },
            {
                icon: "delete", text: Tr.tr("Remove this key"), about: Tr.tr("From the list, the keyboard keeps it"),
                shown: () => root.key?.own ?? false,
                run: () => {
                    const { board, code } = root.key;
                    root.dk.close();
                    root.dk.remove(board, code);
                }
            }
        ]
    }
}
