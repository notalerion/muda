// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import qs.pieces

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

        Keys.onShortcutOverride: event => event.accepted = root.dk.learning !== ""
        Keys.onPressed: event => event.accepted = root.dk.pressed(event)
    }

    component Cap: Rectangle {
        property alias text: cap.text

        width: Math.max(36, cap.implicitWidth + 20)
        height: 32
        radius: 4
        color: root.kit.inputBg
        border.width: 1
        border.color: root.kit.inputBorder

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
            const near = [...(root.layouts?.list ?? []).map(l => root.dk.layoutCode(l)), root.dk?.layoutOf(root.board)];
            return [{ text: root.tr("As the system"), value: "" }, ...(root.dk?.layoutChoices ?? []).filter(l => near.includes(l.value)), { text: root.tr("Another one"), value: "more" }];
        }
        value: root.dk?.layoutOf(root.board) ?? ""
        onPicked: value => {
            if (value === "more")
                chooser.ask(root.tr("Layout of this keyboard"), root.dk.layoutChoices, v => root.dk.setLayout(root.board, v));
            else
                root.dk.setLayout(root.board, value);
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
                    radius: root.kit.cardRadius
                    color: area.containsMouse && !row.fixed ? root.kit.cardHover : root.kit.cardColor
                    border.width: 1
                    border.color: root.kit.cardBorderColor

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
            text: root.dk?.facts(root.key).join(". ") ?? ""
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
        choices: root.dk?.kindChoices ?? []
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
            onPressed: root.dk.dropStep(index)
        }
    }
    ComboRow {
        page: root
        visible: root.key !== null && (root.dk?.several ?? false)
        title: root.tr("Then")
        otherText: root.tr("Add")
        choices: root.dk?.stepChoices ?? []
        value: root.dk?.stepKind ?? ""
        onPicked: value => root.dk.chooseStep(value)
    }
    ButtonRow {
        page: root
        visible: root.key !== null && (root.dk?.asked === "action" || root.dk?.asked === "program")
        title: root.dk?.asked === "program" ? root.tr("Program") : root.tr("What")
        sub: !root.dk?.several && root.key?.job?.do === root.dk?.asked ? root.dk.describe(root.key.job) : root.tr("Nothing chosen yet")
        button: root.tr("Choose")
        onPressed: {
            if (root.dk.asked === "program")
                chooser.ask(root.tr("Program"), root.dk.programChoices, v => root.dk.chooseProgram(v));
            else
                chooser.ask(root.tr("What"), root.dk.actionChoices, v => root.dk.chooseAction(v));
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
            onClicked: root.dk.undoEdited()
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
            model: Find.find(chooser.choices, search.text, c => c.text)

            delegate: Rectangle {
                id: item

                required property var modelData

                width: list.width
                height: 36
                radius: 4
                color: item.modelData.value === chooser.chosen || over.containsMouse ? root.kit.navHover : "transparent"

                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: item.modelData.value === chooser.chosen
                    width: 3
                    height: 16
                    radius: 2
                    color: root.kit.accent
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
                Tap {
                    id: over

                    anchors.fill: parent
                    onClicked: chooser.chosen = item.modelData.value
                }
            }
        }
    }
}
