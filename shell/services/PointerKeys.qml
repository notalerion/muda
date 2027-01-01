// SPDX-License-Identifier: GPL-3.0-or-later
// The pointer by keys as the bars and pages see it; hypr/hyprland/pointer_keys.lua hears the keys and reads the same file at login.
// From: ScreenKeys.qml
pragma Singleton

import QtQuick
import Quickshell
import Caelestia.I18n
import qs.utils

Singleton {
    id: root

    readonly property bool on: Boolean(kept.values.on)
    readonly property bool letters: Boolean(kept.values.letters)
    property bool moving: false
    readonly property bool holding: Boolean(hand.item?.holding)
    readonly property bool partMissing: root.on && hand.item === null
    readonly property string shortcut: Tr.tr("Win + Ctrl + M")
    readonly property var pad: [["7", "↖"], ["8", "↑"], ["9", "↗"], ["4", "←"], ["5", Tr.tr("Click")], ["6", "→"], ["1", "↙"], ["2", "↓"], ["3", "↘"], ["0", Tr.tr("Hold")], [".", Tr.tr("Let go")], ["+", Tr.tr("Double click")], ["/", Tr.tr("5 is left")], ["*", Tr.tr("5 is middle")], ["-", Tr.tr("5 is right")]]
    readonly property var letterKeys: [["7", "↖"], ["8", "↑"], ["9", "↗"], ["U", "←"], ["I", Tr.tr("Click")], ["O", "→"], ["J", "↙"], ["K", "↓"], ["L", "↘"], ["M", Tr.tr("Hold")], [".", Tr.tr("Let go")], [",", Tr.tr("Double click")], ["0", Tr.tr("I is left")], ["P", Tr.tr("I is right")]]
    readonly property var keys: root.letters ? root.letterKeys : root.pad
    readonly property string sentence: {
        if (root.partMissing)
            return Tr.tr("A part of it is missing here; it comes with the next update of the desktop");
        if (root.holding)
            return Tr.tr("The mouse button stays pressed");
        if (root.letters)
            return root.moving ? Tr.tr("The letters move the pointer. %1 gives them back").arg(root.shortcut) : Tr.tr("The letters write. %1 lends them to the pointer").arg(root.shortcut);
        return root.moving ? Tr.tr("The number pad moves the pointer. Num Lock gives the numbers back") : Tr.tr("The number pad writes numbers. Num Lock lends it to the pointer");
    }

    signal switched

    function setOn(on: bool): void {
        kept.change({ on: on });
        root.apply(false);
    }

    function setLetters(letters: bool): void {
        kept.change({ letters: letters });
        root.apply(false);
    }

    function apply(lend: bool): void {
        Hypr.extras.message(`eval require("hyprland.pointer_keys").set(${root.on}, ${root.letters}, ${lend})`);
    }

    Kept {
        id: kept

        name: "pointer-keys"
        standards: ({ on: false, letters: false })
    }

    LazyLoader {
        id: hand

        active: root.on
        source: Qt.resolvedUrl("PointerHand.qml")
    }

    Connections {
        target: Hypr

        function onTold(topic: string, text: string): void {
            if (topic === "pointerWay") {
                const [x, y, pace] = text.split(",");
                hand.item?.go(Number(x), Number(y), pace);
            } else if (topic === "pointerPress") {
                hand.item?.act(text);
            } else if (topic === "pointerMoves") {
                root.moving = text === "true";
                if (!root.moving)
                    hand.item?.rest();
            } else if (topic === "pointerKeysAsked") {
                kept.change({ on: !root.on });
                root.apply(true);
                root.switched();
            }
        }
    }
}
