// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import Caelestia.I18n
import qs.pieces
import qs.modules.nexus
import qs.modules.nexus.common

RowsPage {
    id: root

    readonly property var inputs: SettingsKit.services?.inputs ?? null
    readonly property var v: root.inputs?.values ?? ({})
    readonly property var swipes: [{ text: Tr.tr("Switch programs"), value: "programs" }, { text: Tr.tr("Switch workspaces"), value: "desktops" }, { text: Tr.tr("Nothing"), value: "nothing" }]
    readonly property bool touchpadThere: (root.inputs?.touchpads.length ?? 0) > 0

    property string opened
    property string part
    readonly property bool whole: root.part === ""

    function keep(key: string, value: var): void {
        root.inputs.set(key, value);
    }

    function way(page: string): void {
        root.nState.go(SettingsKit.pageIndex(page));
    }

    function mouseRows(mouse: var): var {
        return {
            leftHanded: { key: "leftHanded", icon: "mouse", text: Tr.tr("Primary button"), choices: [{ text: Tr.tr("Left"), value: false }, { text: Tr.tr("Right"), value: true }] },
            speed: { key: "speed", icon: "mouse", text: Tr.tr("Pointer speed"), low: -1, high: 1, step: 0.05 },
            precision: { key: "precision", icon: "speed", text: Tr.tr("Pointer acceleration") },
            scrollSpeed: { key: "scrollSpeed", icon: "tune", text: Tr.tr("Scrolling speed"), low: 0.2, high: 3, step: 0.05 },
            naturalScroll: root.scrollWay("naturalScroll"),
            holdScroll: { key: "holdScroll", icon: "mouse", text: Tr.tr("Scroll while a button is held"), choices: () => root.inputs?.holdScrollChoices(mouse) ?? [] }
        };
    }

    function scrollWay(key: string): var {
        return { key, icon: "shuffle", text: Tr.tr("Scrolling direction"), choices: [{ text: Tr.tr("Normal"), value: false }, { text: Tr.tr("Reversed"), value: true }] };
    }

    function rowsForAll(): var {
        const { leftHanded, speed, precision, scrollSpeed, naturalScroll, holdScroll } = root.mouseRows(null);
        precision.about = Tr.tr("The pointer goes further when the mouse moves fast");
        holdScroll.about = () => root.inputs?.holdScrollSays ?? "";
        return [
            leftHanded, speed, precision,
            {
                key: "middlePaste", icon: "clipboard", text: Tr.tr("Paste what is marked with the middle button"),
                about: Tr.tr("Mark words, then press the wheel where they go. What you copied stays as it is")
            },
            scrollSpeed, naturalScroll, holdScroll,
            { note: () => root.inputs?.holdScrollNote ?? "" },
            {
                key: "doubleClick", icon: "schedule", text: Tr.tr("Double-click speed"), about: Tr.tr("Programs that are open take it when they start again"),
                choices: [{ text: Tr.tr("Slow"), value: 700 }, { text: Tr.tr("Medium"), value: 500 }, { text: Tr.tr("Normal"), value: 400 }, { text: Tr.tr("Fast"), value: 250 }],
                otherwise: () => `${root.v.doubleClick} ms`
            }
        ];
    }

    function rowsForOne(mouse: var): var {
        const { leftHanded, speed, precision, scrollSpeed, naturalScroll, holdScroll } = root.mouseRows(mouse);
        const shown = () => root.inputs.ownOf(mouse) !== null;
        return [
            { text: Tr.tr("Its own settings"), get: shown, set: on => root.inputs.setApart(mouse, on) },
            ...[speed, precision, leftHanded, scrollSpeed, naturalScroll, holdScroll].map(row => Object.assign(row, { shown }))
        ];
    }

    title: Tr.tr("Mouse, touchpad, keyboard and pen")
    reads: root.inputs

    Component.onCompleted: {
        root.part = SettingsKit.kit?.table?.page(root.nState.currentPageIdx)?.name ?? "";
        SettingsKit.services?.access?.load();
    }

    component Part: SettingRows {
        required property string of
        property string heading

        visible: root.whole || root.part === of
        first: !root.whole
        title: root.whole ? heading : ""
        values: root.v
        keep: root.keep
    }

    component Related: SettingRows {
        required property string of

        visible: root.part === of
        title: Tr.tr("Related settings")
    }

    Part {
        of: "mouse"
        first: true
        heading: Tr.tr("Mouse")
        table: root.rowsForAll()
    }

    Group {
        visible: (root.whole || root.part === "mouse") && (root.inputs?.apart.length ?? 0) > 0
        title: Tr.tr("Each mouse")

        Repeater {
            model: KeyedRows {
                objectProp: "name"
                rows: root.inputs?.apart ?? []
            }

            FoldRow {
                id: mouse

                required property var modelData
                readonly property var own: root.inputs.ownOf(mouse.modelData)

                icon: "mouse"
                text: mouse.modelData.title
                subtext: mouse.own ? Tr.tr("Has its own settings") : Tr.tr("Like all others")
                open: root.opened === mouse.modelData.name
                onClicked: root.opened = mouse.open ? "" : mouse.modelData.name

                SettingRows {
                    first: true
                    values: mouse.own ?? root.v
                    keep: (key, value) => root.inputs.setOwn(mouse.modelData, { [key]: value })
                    table: root.rowsForOne(mouse.modelData)
                }
            }
        }
    }

    Group {
        visible: root.whole || root.part === "mouse"
        title: Tr.tr("Mouse pointer")

        PointerRow {}

        RowTable {
            values: root.v
            keep: root.keep
            table: [
                { key: "hideTyping", icon: "keyboard", text: Tr.tr("Hide the pointer while typing"), about: Tr.tr("It comes back when the mouse moves. Not in a game or in full screen") },
                {
                    key: "hideResting", icon: "pointer", text: Tr.tr("Hide the pointer when it rests"), otherwise: () => `${root.v.hideResting} s`,
                    choices: [{ text: Tr.tr("Never"), value: 0 }, { text: Tr.tr("After 3 seconds"), value: 3 }, { text: Tr.tr("After 10 seconds"), value: 10 }, { text: Tr.tr("After 30 seconds"), value: 30 }]
                }
            ]
        }
    }

    Related {
        of: "mouse"
        table: [{ icon: "accessibility", text: Tr.tr("Accessibility"), about: Tr.tr("Text size, pointer, magnifier"), open: () => root.way("accessibility") }]
    }

    Part {
        of: "touchpad"
        heading: root.touchpadThere ? Tr.tr("Touchpad") : Tr.tr("Touchpad (none connected now)")
        table: [
            { note: () => root.whole || root.touchpadThere ? "" : Tr.tr("This computer has no touchpad now. What you choose counts as soon as there is one.") },
            { key: "touchpad", icon: "touchpad", text: Tr.tr("Touchpad"), off: () => !root.touchpadThere },
            { key: "touchpadSpeed", icon: "mouse", text: Tr.tr("Pointer speed"), low: -1, high: 1, step: 0.05, off: () => !root.touchpadThere },
            { key: "tapClick", icon: "touch_app", text: Tr.tr("Tap to click") },
            { key: "tapDrag", icon: "touch_app", text: Tr.tr("Tap twice and drag") },
            { key: "twoFingerRight", icon: "touchpad", text: Tr.tr("Right-click"), choices: [{ text: Tr.tr("Two fingers"), value: true }, { text: Tr.tr("Lower right corner"), value: false }] },
            { key: "typingOff", icon: "keyboard", text: Tr.tr("Ignore it while typing") },
            { key: "touchpadScroll", icon: "tune", text: Tr.tr("Scrolling speed"), low: 0.1, high: 1.5, step: 0.05 },
            root.scrollWay("touchpadNatural"),
            { key: "threeFingers", icon: "swipe", text: Tr.tr("Three fingers to the side"), choices: root.swipes },
            { key: "fourFingers", icon: "swipe", text: Tr.tr("Four fingers to the side"), choices: root.swipes },
            {
                icon: "swipe", text: Tr.tr("Swipes & hot corners"), about: Tr.tr("Up and down with three and four fingers, corners of the screen"),
                shown: () => !root.whole, open: () => root.way("touch")
            }
        ]
    }

    SettingRows {
        visible: (root.whole || root.part === "pen") && Boolean(root.inputs?.touchThere)
        title: Tr.tr("Touch screen")
        table: [
            {
                icon: "touch_app", text: Tr.tr("Touch screen"), off: () => root.inputs?.touchNeeded,
                about: () => root.inputs?.touchNeeded ? Tr.tr("Stays on: there is no mouse, touchpad or keyboard to switch it on again") : Tr.tr("Off, it comes on by itself when no mouse, touchpad or keyboard is left"),
                get: () => root.inputs?.touchOn ?? true, set: on => root.inputs.setTouch(on)
            }
        ]
    }

    Part {
        of: "typing"
        heading: Tr.tr("Keyboard")
        table: [
            {
                key: "repeatDelay", icon: "schedule", text: Tr.tr("Repeat delay"), otherwise: () => `${root.v.repeatDelay} ms`,
                choices: [{ text: Tr.tr("Short"), value: 250 }, { text: Tr.tr("Medium"), value: 400 }, { text: Tr.tr("Long"), value: 600 }, { text: Tr.tr("Very long"), value: 1000 }]
            },
            { key: "repeatRate", icon: "keyboard", text: Tr.tr("Repeat rate"), about: Tr.tr("Characters per second"), from: 5, to: 80, step: 5 },
            { icon: "keyboard", text: Tr.tr("Hold down a key here to test"), hint: "", shown: () => !root.whole },
            { key: "numLock", icon: "keyboard", text: Tr.tr("Num Lock on after signing in") },
            { icon: "keyboard", text: Tr.tr("Say when Caps Lock or Num Lock changes"), get: () => root.inputs?.lockKeysShown ?? true, set: on => root.inputs.showLockKeys(on) }
        ]
    }

    Related {
        of: "typing"
        table: [
            {
                icon: "keyboard", text: Tr.tr("Special keys"), about: Tr.tr("What each key does, new keys, layout of each keyboard"),
                shown: () => SettingsKit.services?.deviceKeys?.available, open: () => root.way("special-keys")
            },
            { icon: "language", text: Tr.tr("Language & region"), about: Tr.tr("Keyboard layouts and languages"), open: () => root.way("language") }
        ]
    }

    Part {
        of: "pen"
        heading: Tr.tr("Pen")
        table: [
            { note: () => !root.whole && root.inputs?.pens.length === 0 ? Tr.tr("No pen or drawing tablet is connected now. What you choose counts as soon as there is one.") : "" },
            { each: () => root.whole ? [] : root.inputs?.pens, row: pen => ({ id: pen, icon: "pen", text: pen, value: Tr.tr("Connected") }) },
            { key: "penLeft", icon: "pen", text: Tr.tr("Writing hand"), choices: [{ text: Tr.tr("Right"), value: false }, { text: Tr.tr("Left"), value: true }] },
            {
                key: "penScreen", icon: "monitor", text: Tr.tr("Screen for the pen"), otherwise: () => root.v.penScreen ?? "",
                choices: () => [{ text: Tr.tr("All screens"), value: "" }, ...(SettingsKit.services?.displays?.list ?? []).map(s => ({ text: s.model || s.name, value: s.name }))]
            },
            { key: "penRelative", icon: "mouse", text: Tr.tr("Use the pen like a mouse"), about: Tr.tr("The pointer moves from where it is, not to the place on the tablet") }
        ]
    }
}
