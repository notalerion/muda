// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

// What each special key does; a key leads to its choices, in the same page
Column {
    id: root

    property var kit: null
    property var nState: null
    property var sys: null
    property var services: null

    readonly property var dk: root.services?.deviceKeys ?? null
    readonly property var layouts: root.services?.layouts ?? null
    readonly property var key: root.dk?.editedKey ?? null
    readonly property var heard: root.dk?.heard ?? null
    readonly property bool waiting: (root.dk?.learning ?? "") !== ""
    property string board: "all"

    spacing: 18

    function tr(text: string): string {
        return root.kit ? root.kit.tr(text) : text;
    }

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

    // Gets the pressed key while one is waited for
    Item {
        id: ear

        Keys.onPressed: event => event.accepted = root.dk.pressed(event)
    }

    Words {
        kit: root.kit
        bad: true
        text: root.dk?.error ?? ""
    }

    Group {
        kit: root.kit
        visible: root.key === null
        title: root.tr("Keyboard")

        Choice {
            kit: root.kit
            visible: (root.dk?.boards.length ?? 0) > 0
            title: root.tr("Keys of")
            choices: root.dk?.places ?? []
            value: root.board
            onPicked: v => root.board = v
        }
        Finder {
            kit: root.kit
            visible: root.board !== "all"
            title: root.tr("Layout of this keyboard")
            choices: [{ text: root.tr("As the system"), value: "" }, ...(root.layouts?.all ?? []).map(l => ({ text: l.name, value: `${l.layout}:${l.variant}` }))]
            value: {
                const own = root.dk?.ownLayouts[root.board];
                return own ? `${own.layout}:${own.variant}` : "";
            }
            onPicked: v => root.dk.setLayout(root.board, ...(v ? v.split(":") : ["", ""]))
        }
        Toggle {
            kit: root.kit
            visible: root.board === "all"
            title: root.tr("Ready-made jobs")
            sub: root.tr("What the maker's keys do when you chose nothing")
            on: root.dk?.presets ?? true
            onMoved: v => root.dk.setPresets(v)
        }
        Line {
            kit: root.kit
            title: root.waiting ? root.tr("Press the key now") : root.tr("Find a key")
            sub: root.waiting ? root.tr("Escape to stop") : root.dk?.silent ? root.tr("Nothing arrived. The keyboard or the computer uses this key itself") : root.tr("Press it, and give it a job")
            actions: [{ text: root.waiting ? root.tr("Cancel") : root.tr("Press"), run: () => root.waiting ? root.dk.forget() : root.dk.learn("key") }]
        }
        Entry {
            id: newName

            kit: root.kit
            visible: root.heard !== null && !root.heard.known
            title: root.tr("New key: what is written on it?")
            hint: root.tr("Name, then Enter")
            onVisibleChanged: {
                if (visible)
                    newName.input.forceActiveFocus();
            }
            onAccepted: {
                root.dk.adopt(newName.text);
                newName.text = "";
            }
        }
    }

    Repeater {
        model: root.key ? [] : root.dk?.sections(root.board) ?? []

        Group {
            id: group

            required property var modelData

            kit: root.kit
            title: group.modelData.title

            Repeater {
                model: group.modelData.keys

                Line {
                    required property var modelData

                    kit: root.kit
                    clickable: modelData.by !== "kernel"
                    title: modelData.name
                    sub: root.dk.note(modelData)
                    value: root.dk.describe(modelData.job)
                    onClicked: root.dk.edit(modelData.board, modelData.code)
                }
            }
        }
    }
    Words {
        kit: root.kit
        text: !root.key && root.board !== "all" && (root.dk?.of(root.board).length ?? 0) === 0 ? root.tr("Its keys do the same as on every keyboard. Find a key to give it another job here alone.") : ""
    }

    Group {
        kit: root.kit
        visible: root.key !== null
        title: root.key?.name ?? ""

        Line {
            kit: root.kit
            title: root.dk?.describe(root.key?.job) ?? ""
            sub: root.key ? root.dk.note(root.key) : ""
            actions: [
                ...(root.key?.own ? [{
                        text: root.tr("Remove"),
                        bad: true,
                        run: () => {
                            const { board, code } = root.key;
                            root.dk.close();
                            root.dk.remove(board, code);
                        }
                    }] : []),
                ...(root.key?.chosen ? [{
                        text: root.tr("As it was"),
                        run: () => {
                            root.dk.reset(root.key.board, root.key.code);
                            root.dk.close();
                        }
                    }] : []),
                { text: root.tr("All keys"), run: () => root.dk.close() }
            ]
        }
        Choice {
            kit: root.kit
            visible: (root.dk?.boards.length ?? 0) > 1
            title: root.tr("Where")
            sub: root.tr("The same key can do something else on another keyboard")
            choices: root.dk?.places ?? []
            value: root.key?.board ?? "all"
            onPicked: v => root.dk.edit(v, root.key.code)
        }
        Choice {
            kit: root.kit
            title: root.tr("This key should")
            otherText: root.tr("Choose")
            choices: (root.dk?.kinds ?? []).map(k => ({ text: k.name, value: k.id }))
            value: root.dk?.kind ?? ""
            onPicked: v => root.dk.setKind(v)
        }
        Repeater {
            model: root.dk?.several ? root.dk.steps : []

            Line {
                required property var modelData
                required property int index

                kit: root.kit
                title: `${index + 1}. ${root.dk.describe(modelData)}`
                actions: [{ text: root.tr("Remove"), run: () => root.dk.setSteps(root.dk.steps.filter((s, i) => i !== index)) }]
            }
        }
        Choice {
            kit: root.kit
            visible: root.dk?.several ?? false
            title: root.tr("Then")
            otherText: root.tr("Add")
            choices: [...(root.dk?.kinds ?? []).filter(k => k.id !== "macro" && k.id !== "nothing").map(k => ({ text: k.name, value: k.id })), { text: root.tr("Wait a moment"), value: "wait" }]
            value: root.dk?.stepKind ?? ""
            onPicked: v => v === "wait" ? root.dk.choose({ do: "wait", ms: 300 }) : root.dk.stepKind = v
        }
        Finder {
            kit: root.kit
            visible: root.dk?.asked === "action"
            title: root.tr("What")
            otherText: root.tr("Nothing chosen yet")
            choices: (root.dk?.actions ?? []).map(a => ({ text: `${a.group}: ${a.name}`, value: a.id }))
            value: root.dk?.several ? "" : root.key?.job?.id ?? ""
            onPicked: v => root.dk.choose({ do: "action", id: v })
        }
        Finder {
            kit: root.kit
            visible: root.dk?.asked === "program"
            title: root.tr("Program")
            otherText: root.tr("Nothing chosen yet")
            choices: (root.dk?.programs ?? []).map(p => ({ text: p.name, value: p.id }))
            value: root.dk?.several ? "" : root.key?.job?.app ?? ""
            onPicked: v => root.dk.choose({ do: "program", app: v, name: root.dk.programs.find(p => p.id === v)?.name ?? "" })
        }
        Line {
            kit: root.kit
            visible: root.dk?.asked === "keys"
            title: root.waiting ? root.tr("Press the shortcut now") : root.tr("Shortcut")
            sub: root.waiting ? root.tr("Escape to stop") : root.key?.job?.keys ?? ""
            actions: [{ text: root.waiting ? root.tr("Cancel") : root.tr("Record"), run: () => root.waiting ? root.dk.forget() : root.dk.learn("shortcut") }]
        }
        Entry {
            id: words

            kit: root.kit
            visible: root.dk?.asked === "text"
            title: root.tr("Text, no passwords")
            hint: root.tr("Then Enter")
            onVisibleChanged: text = root.dk?.several ? "" : root.key?.job?.text ?? ""
            onAccepted: {
                if (words.text !== "")
                    root.dk.choose({ do: "text", text: words.text });
            }
        }
    }
}
