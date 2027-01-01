// SPDX-License-Identifier: GPL-3.0-or-later
// From: shell/modules/screenkeys (end-4/dots-hyprland, onScreenKeyboard, GPL-3.0): the rows and what stands on a key, in keys.js.
// New: how it types. It writes into the field itself. InputMethod=qtvirtualkeyboard of SDDM takes the dead keys away from a
// real keyboard (á arrives as a), and whoever has such a letter in the password could no longer sign in.
pragma ComponentBehavior: Bound

import QtQuick
import "keys.js" as Keys

Rectangle {
    id: root

    required property var login
    readonly property var look: root.login.boardLook

    readonly property var labels: (known.item ?? spare.item)?.layouts[Number(root.login.keyboardRef?.currentLayout ?? 0)] ?? spare.item?.layouts[0] ?? {}
    readonly property var letterRows: {
        const TAB = 15, UP = 103, DELETE = 111;
        return Keys.rowsFor(root.labels).slice(0, 4).map(row => row.filter(key => ![TAB, UP, DELETE].includes(key.code)));
    }
    readonly property var lastRow: [
        { act: "hide", width: 1.5, icon: "hide" },
        ...(root.login.severalKeyboards ? [{ act: "layout", width: 1.5, text: root.login.kbShortName }] : []),
        { code: 57, width: 7, space: true },
        { mod: "altgr", width: 1.5, text: "AltGr" }
    ]
    readonly property var pictures: ({ 14: "backspace", 28: "enter", 42: "shift", 58: "capslock" })
    readonly property real gap: Math.max(3, Math.round(root.height * 0.014))
    readonly property real unit: Math.min(root.width / Keys.UNITS, root.height / 5 * 1.5)
    readonly property real keyHeight: (root.height - 6 * root.gap) / 5

    readonly property var deadThenSpaceInX: ({ "\u0300": "`", "\u0301": "'", "\u0302": "^", "\u0303": "~", "\u0308": "\"" })
    readonly property var deadTwiceInX: ({ "\u0300": "`", "\u0301": "\u00b4", "\u0302": "^", "\u0303": "~", "\u0308": "\u00a8" })

    property var mods: ({})
    property bool caps: false
    property string dead: ""

    function press(key: var): void {
        if (key.act === "hide")
            root.login.boardOpen = false;
        else if (key.act === "layout")
            root.login.cycleKeyboardLayout();
        else if (key.mod)
            root.mods = Keys.nextMods(root.mods, key.mod);
        else if (key.caps)
            root.caps = !root.caps;
        else if (key.code === 14)
            root.dead !== "" ? root.dead = "" : root.login.eraseInField();
        else if (key.code === 28)
            root.login.enterField();
        else
            root.write(key.space ? " " : root.labelOf(key));
    }

    function write(text: string): void {
        root.mods = Keys.afterKey(root.mods);
        if (root.dead === "" && /^[\u0300-\u036f]$/.test(text)) {
            root.dead = text;
            return;
        }
        const whole = root.dead === "" ? text : text === " " ? root.deadThenSpaceInX[root.dead] ?? "" : text === root.dead ? root.deadTwiceInX[root.dead] ?? "" : (text + root.dead).normalize("NFC");
        const makesOneLetter = root.dead === "" || whole.length === 1;
        root.dead = "";
        if (whole !== "" && makesOneLetter)
            root.login.writeInField(whole);
    }

    function labelOf(key: var): string {
        return Keys.label(root.labels[key.code], root.mods.shift > 0, root.mods.altgr > 0, root.caps);
    }

    color: root.look.ground

    Loader {
        id: known

        source: "file:///run/muda-sign-in/Letters.qml"
    }
    Loader {
        id: spare

        source: "Letters.qml"
    }

    MouseArea {
        anchors.fill: parent
    }

    Column {
        anchors.centerIn: parent
        spacing: root.gap

        Repeater {
            model: [...root.letterRows, root.lastRow]

            Row {
                id: line

                required property var modelData

                anchors.horizontalCenter: parent.horizontalCenter
                spacing: root.gap

                Repeater {
                    model: line.modelData

                    Rectangle {
                        id: key

                        required property var modelData
                        readonly property string picture: key.modelData.act === "hide" ? "hide" : root.pictures[key.modelData.code] ?? ""
                        readonly property string letter: key.modelData.space ? "" : key.modelData.text ?? root.labelOf(key.modelData)
                        readonly property int hold: root.mods[key.modelData.mod] ?? 0
                        readonly property bool lit: key.hold > 0 || Boolean(key.modelData.caps && root.caps)
                        readonly property color letters: key.lit ? root.look.ground : root.look.ink

                        width: key.modelData.width * root.unit - root.gap
                        height: root.keyHeight
                        radius: Math.min(root.look.corner, height / 2)
                        color: key.lit ? root.look.ink : root.look.key
                        border.width: key.hold === 2 ? 2 : 0
                        border.color: root.look.key
                        Accessible.role: Accessible.Button
                        Accessible.name: key.letter || key.picture
                        Accessible.onPressAction: root.press(key.modelData)

                        TapHandler {
                            gesturePolicy: TapHandler.WithinBounds
                            onPressedChanged: {
                                if (pressed)
                                    root.press(key.modelData);
                            }
                        }
                        Text {
                            anchors.centerIn: parent
                            visible: key.picture === ""
                            text: /^[\u0300-\u036f]$/.test(key.letter) ? `\u00a0${key.letter}` : key.letter
                            textFormat: Text.PlainText
                            color: key.letters
                            font.family: root.login.uiFont
                            font.pixelSize: Math.round(key.height * (key.letter.length > 2 ? 0.28 : 0.42))
                        }
                        Sign {
                            anchors.centerIn: parent
                            visible: key.picture !== ""
                            picture: key.picture
                            ink: key.letters
                            width: Math.round(key.height * 0.44)
                        }
                    }
                }
            }
        }
    }
}
