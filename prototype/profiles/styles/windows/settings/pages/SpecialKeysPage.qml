// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

// What each special key does, laid out like Keyboard Manager of PowerToys: the key as a cap at the left,
// its job at the right. A key leads to its choices, in the same page
Page {
    id: root

    readonly property var dk: root.services?.deviceKeys ?? null
    readonly property var layouts: root.services?.layouts ?? null
    readonly property var key: root.dk?.editedKey ?? null
    readonly property var heard: root.dk?.heard ?? null
    readonly property bool waiting: (root.dk?.learning ?? "") !== ""
    property string board: "all"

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

    component Cap: Rectangle {
        property alias text: cap.text

        width: Math.max(36, cap.implicitWidth + 20)
        height: 32
        radius: 4
        color: root.kit?.inputBg ?? "#2d2d2d"
        border.width: 1
        border.color: root.kit?.inputBorder ?? "#3d3d3d"

        Label {
            id: cap

            anchors.centerIn: parent
            page: root
        }
    }

    ErrorLabel {
        page: root
        visible: text !== ""
        text: root.dk?.error ?? ""
    }

    // --- All keys

    ComboRow {
        page: root
        visible: !root.key && (root.dk?.boards.length ?? 0) > 0
        icon: "keyboard"
        title: root.tr("Keyboard")
        choices: root.dk?.places ?? []
        value: root.board
        onPicked: value => root.board = value
    }
    ComboRow {
        page: root
        visible: !root.key && root.board !== "all"
        icon: "globe"
        title: root.tr("Layout of this keyboard")
        choices: {
            const own = root.dk?.ownLayouts[root.board];
            const used = root.layouts?.list ?? [];
            const text = l => root.layouts.all.find(a => a.layout === l.layout && a.variant === l.variant)?.name ?? l.layout;
            const some = [...used, ...(own && !used.some(l => l.layout === own.layout && l.variant === own.variant) ? [own] : [])];
            return [{ text: root.tr("As the system"), value: "" }, ...some.map(l => ({ text: text(l), value: `${l.layout}:${l.variant}` })), { text: root.tr("Another one"), value: "more" }];
        }
        value: {
            const own = root.dk?.ownLayouts[root.board];
            return own ? `${own.layout}:${own.variant}` : "";
        }
        onPicked: value => {
            if (value === "more")
                chooser.ask(root.tr("Layout of this keyboard"), root.layouts.all.map(l => ({ text: l.name, value: `${l.layout}:${l.variant}` })), v => root.dk.setLayout(root.board, ...v.split(":")));
            else
                root.dk.setLayout(root.board, ...(value ? value.split(":") : ["", ""]));
        }
    }
    SwitchRow {
        page: root
        visible: !root.key && root.board === "all"
        title: root.tr("Ready-made jobs")
        sub: root.tr("What the maker's keys do when you chose nothing")
        on: root.dk?.presets ?? true
        onMoved: on => root.dk.setPresets(on)
    }
    ButtonRow {
        page: root
        visible: !root.key
        icon: "add"
        title: root.waiting ? root.tr("Press the key now") : root.tr("Find a key")
        sub: root.waiting ? root.tr("Escape to stop") : root.dk?.silent ? root.tr("Nothing arrived. The keyboard or the computer uses this key itself") : root.tr("Press it, and give it a job")
        button: root.waiting ? root.tr("Cancel") : root.tr("Select")
        onPressed: root.waiting ? root.dk.forget() : root.dk.learn("key")
    }
    Card {
        page: root
        visible: !root.key && root.heard !== null && !root.heard.known

        TextBox {
            id: newName

            page: root
            width: parent.width - 120
            hint: root.tr("New key: what is written on it?")
            onAccepted: {
                root.dk.adopt(newName.text);
                newName.text = "";
            }
        }
        PushButton {
            x: parent.width - width
            page: root
            primary: true
            text: root.tr("Add")
            onClicked: newName.accepted()
        }
    }

    Repeater {
        model: root.key ? [] : root.dk?.sections(root.board) ?? []

        Column {
            id: group

            required property var modelData

            width: root.width
            spacing: 4

            Heading {
                page: root
                text: group.modelData.title
            }
            Repeater {
                model: group.modelData.keys

                Rectangle {
                    id: row

                    required property var modelData
                    readonly property bool fixed: row.modelData.by === "kernel"

                    width: group.width
                    height: Math.max(56, words.height + 20)
                    radius: root.kit?.cardRadius ?? 4
                    color: area.containsMouse && !row.fixed ? (root.kit?.cardHover ?? "#323232") : (root.kit?.cardColor ?? "#2b2b2b")
                    border.width: 1
                    border.color: root.kit?.cardBorderColor ?? "#353535"

                    Cap {
                        x: 16
                        anchors.verticalCenter: parent.verticalCenter
                        opacity: row.fixed ? 0.5 : 1
                        text: row.modelData.name
                    }
                    Column {
                        id: words

                        x: 220
                        width: parent.width - x - 40
                        anchors.verticalCenter: parent.verticalCenter

                        Label {
                            page: root
                            width: parent.width
                            text: root.dk.describe(row.modelData.job)
                            textFormat: Text.PlainText
                            elide: Text.ElideRight
                        }
                        Label {
                            page: root
                            width: parent.width
                            visible: text !== ""
                            soft: true
                            font.pixelSize: 12
                            wrapMode: Text.WordWrap
                            text: root.dk.note(row.modelData)
                        }
                    }
                    MouseArea {
                        id: area

                        anchors.fill: parent
                        enabled: !row.fixed
                        hoverEnabled: true
                        onClicked: root.dk.edit(row.modelData.board, row.modelData.code)
                    }
                }
            }
        }
    }
    Label {
        page: root
        width: root.width
        visible: !root.key && root.board !== "all" && (root.dk?.of(root.board).length ?? 0) === 0
        soft: true
        wrapMode: Text.WordWrap
        text: root.tr("Its keys do the same as on every keyboard. Find a key to give it another job here alone.")
    }

    // --- One key

    Card {
        page: root
        visible: root.key !== null

        Cap {
            id: big

            text: root.key?.name ?? ""
        }
        Label {
            x: big.width + 16
            width: parent.width - x - 120
            height: 32
            verticalAlignment: Text.AlignVCenter
            page: root
            textFormat: Text.PlainText
            elide: Text.ElideRight
            text: [root.dk?.describe(root.key?.job) ?? "", root.key ? root.dk.note(root.key) : ""].filter(Boolean).join(". ")
        }
        PushButton {
            x: parent.width - width
            page: root
            text: root.tr("All keys")
            onClicked: root.dk.close()
        }
    }
    ComboRow {
        page: root
        visible: root.key !== null && (root.dk?.boards.length ?? 0) > 1
        title: root.tr("Where")
        sub: root.tr("The same key can do something else on another keyboard")
        choices: root.dk?.places ?? []
        value: root.key?.board ?? "all"
        onPicked: value => root.dk.edit(value, root.key.code)
    }
    ComboRow {
        page: root
        visible: root.key !== null
        title: root.tr("This key should")
        otherText: root.tr("Choose")
        choices: (root.dk?.kinds ?? []).map(k => ({ text: k.name, value: k.id }))
        value: root.dk?.kind ?? ""
        onPicked: value => root.dk.setKind(value)
    }
    Repeater {
        model: root.dk?.several ? root.dk.steps : []

        ButtonRow {
            required property var modelData
            required property int index

            page: root
            title: `${index + 1}. ${root.dk.describe(modelData)}`
            button: root.tr("Remove")
            onPressed: root.dk.setSteps(root.dk.steps.filter((s, i) => i !== index))
        }
    }
    ComboRow {
        page: root
        visible: root.key !== null && (root.dk?.several ?? false)
        title: root.tr("Then")
        otherText: root.tr("Add")
        choices: [...(root.dk?.kinds ?? []).filter(k => k.id !== "macro" && k.id !== "nothing").map(k => ({ text: k.name, value: k.id })), { text: root.tr("Wait a moment"), value: "wait" }]
        value: root.dk?.stepKind ?? ""
        onPicked: value => value === "wait" ? root.dk.choose({ do: "wait", ms: 300 }) : root.dk.stepKind = value
    }
    ButtonRow {
        page: root
        visible: root.key !== null && (root.dk?.asked === "action" || root.dk?.asked === "program")
        title: root.dk?.asked === "program" ? root.tr("Program") : root.tr("What")
        sub: !root.dk?.several && root.key?.job?.do === root.dk?.asked ? root.dk.describe(root.key.job) : root.tr("Nothing chosen yet")
        button: root.tr("Choose")
        onPressed: {
            if (root.dk.asked === "program")
                chooser.ask(root.tr("Program"), root.dk.programs.map(p => ({ text: p.name, value: p.id })), v => root.dk.choose({ do: "program", app: v, name: root.dk.programs.find(p => p.id === v)?.name ?? "" }));
            else
                chooser.ask(root.tr("What"), root.dk.actions.map(a => ({ text: `${a.group}: ${a.name}`, value: a.id })), v => root.dk.choose({ do: "action", id: v }));
        }
    }
    ButtonRow {
        page: root
        visible: root.key !== null && root.dk?.asked === "keys"
        title: root.waiting ? root.tr("Press the shortcut now") : root.tr("Shortcut")
        sub: root.waiting ? root.tr("Escape to stop") : root.key?.job?.keys ?? ""
        button: root.waiting ? root.tr("Cancel") : root.tr("Record")
        onPressed: root.waiting ? root.dk.forget() : root.dk.learn("shortcut")
    }
    Card {
        page: root
        visible: root.key !== null && root.dk?.asked === "text"

        TextBox {
            id: words

            page: root
            width: parent.width - 120
            hint: root.tr("Text to write, no passwords")
            onVisibleChanged: text = root.dk?.several ? "" : root.key?.job?.text ?? ""
            onAccepted: {
                if (words.text !== "")
                    root.dk.choose({ do: "text", text: words.text });
            }
        }
        PushButton {
            x: parent.width - width
            page: root
            primary: true
            text: root.tr("Save")
            onClicked: words.accepted()
        }
    }
    Row {
        visible: root.key !== null
        topPadding: 8
        spacing: 8

        PushButton {
            page: root
            visible: root.key?.chosen ?? false
            text: root.tr("As it was")
            onClicked: {
                root.dk.reset(root.key.board, root.key.code);
                root.dk.close();
            }
        }
        PushButton {
            page: root
            visible: root.key?.own ?? false
            text: root.tr("Remove this key")
            onClicked: {
                const { board, code } = root.key;
                root.dk.close();
                root.dk.remove(board, code);
            }
        }
    }

    // A long list to search in
    Dialog {
        id: chooser

        property var choices: []
        property var done: null
        property string chosen: ""

        function ask(title: string, choices: var, done: var): void {
            chooser.title = title;
            chooser.choices = choices;
            chooser.done = done;
            chooser.chosen = "";
            search.text = "";
            chooser.open();
        }

        page: root
        accept: root.tr("OK")
        ready: chooser.chosen !== ""
        onAccepted: chooser.done(chooser.chosen)

        TextBox {
            id: search

            page: root
            width: parent.width
            hint: root.tr("Search")
        }
        ListView {
            id: list

            width: parent.width
            height: 300
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            model: chooser.choices.filter(c => c.text.toLowerCase().includes(search.text.trim().toLowerCase()))

            delegate: Rectangle {
                id: item

                required property var modelData

                width: list.width
                height: 36
                radius: 4
                color: item.modelData.value === chooser.chosen || over.containsMouse ? (root.kit?.navHover ?? "#0fffffff") : "transparent"

                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: item.modelData.value === chooser.chosen
                    width: 3
                    height: 16
                    radius: 2
                    color: root.kit?.accent ?? "#4cc2ff"
                }
                Label {
                    x: 12
                    width: parent.width - 24
                    anchors.verticalCenter: parent.verticalCenter
                    page: root
                    text: item.modelData.text
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                }
                MouseArea {
                    id: over

                    anchors.fill: parent
                    hoverEnabled: true
                    onClicked: chooser.chosen = item.modelData.value
                }
            }
        }
    }
}
