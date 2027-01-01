// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import qs.pieces
import qs.modules.nexus
import qs.modules.nexus.common

PageBase {
    id: root

    readonly property var inputs: SettingsKit.services?.inputs ?? null
    readonly property var v: root.inputs?.values ?? ({})
    readonly property var swipes: [{ text: Tr.tr("Switch programs"), value: "programs" }, { text: Tr.tr("Switch workspaces"), value: "desktops" }, { text: Tr.tr("Nothing"), value: "nothing" }]
    readonly property var ways: [{ text: Tr.tr("Normal"), value: false }, { text: Tr.tr("Reversed"), value: true }]

    property string opened
    property string part
    readonly property bool touchpadThere: (root.inputs?.touchpads.length ?? 0) > 0

    title: Tr.tr("Mouse, touchpad, keyboard and pen")
    isSubPage: true

    Component.onCompleted: {
        root.part = SettingsKit.kit?.table?.page(root.nState.currentPageIdx)?.name ?? "";
        root.inputs?.hold(true);
        SettingsKit.services?.access?.load();
    }

    Component.onDestruction: root.inputs?.hold(false)

    component Part: ColumnLayout {
        required property string name

        visible: root.part === "" || root.part === name
        z: Array.from(children).some(c => c.z > 0) ? 10 : 0
        Layout.fillWidth: true
        spacing: Tokens.spacing.extraSmall / 2
    }

    component Related: NavRow {
        required property string to

        visible: root.part !== ""
        onClicked: root.nState.go(SettingsKit.pageIndex(to))
    }

    component Speed: SliderRow {
        required property string key
        property real low: -1
        property real high: 1

        value: ((root.v[key] ?? 0) - low) / (high - low)
        valueLabel: `${Math.round(value * 100)}%`
        onMoved: value => root.inputs.set(key, Math.round((low + value * (high - low)) * 20) / 20)
    }

    component Switch: ToggleRow {
        required property string key

        checked: Boolean(root.v[key])
        onToggled: root.inputs.set(key, checked)
    }

    component Choice: ChoiceRow {
        required property string key

        value: root.v[key]
        onPicked: value => root.inputs.set(key, value)
    }

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        Part {
            name: "mouse"

            SectionHeader {
                visible: root.part === ""
                first: true
                text: Tr.tr("Mouse")
            }
            Choice {
                key: "leftHanded"
                icon: "mouse"
                first: true
                label: Tr.tr("Primary button")
                choices: [{ text: Tr.tr("Left"), value: false }, { text: Tr.tr("Right"), value: true }]
            }
            Speed {
                key: "speed"
                icon: "mouse"
                label: Tr.tr("Pointer speed")
            }
            Switch {
                key: "precision"
                icon.name: "speed"
                text: Tr.tr("Pointer acceleration")
                subtext: Tr.tr("The pointer goes further when the mouse moves fast")
            }
            Switch {
                key: "middlePaste"
                icon.name: "clipboard"
                text: Tr.tr("Paste what is marked with the middle button")
                subtext: Tr.tr("Mark words, then press the wheel where they go. What you copied stays as it is")
            }
            Speed {
                key: "scrollSpeed"
                low: 0.2
                high: 3
                icon: "tune"
                label: Tr.tr("Scrolling speed")
            }
            Choice {
                key: "naturalScroll"
                icon: "shuffle"
                label: Tr.tr("Scrolling direction")
                choices: root.ways
            }
            Choice {
                key: "holdScroll"
                icon: "mouse"
                label: Tr.tr("Scroll while a button is held")
                subtext: root.inputs?.holdScrollSays ?? ""
                choices: root.inputs?.holdScrollChoices(null) ?? []
            }
            NoteText {
                text: root.inputs?.holdScrollNote ?? ""
            }
            Choice {
                key: "doubleClick"
                icon: "schedule"
                last: true
                label: Tr.tr("Double-click speed")
                subtext: Tr.tr("Programs that are open take it when they start again")
                fallbackText: `${root.v.doubleClick} ms`
                choices: [{ text: Tr.tr("Slow"), value: 700 }, { text: Tr.tr("Medium"), value: 500 }, { text: Tr.tr("Normal"), value: 400 }, { text: Tr.tr("Fast"), value: 250 }]
            }

            Group {
                visible: (root.inputs?.apart.length ?? 0) > 0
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
                        readonly property var shown: mouse.own ?? root.v

                        icon: "mouse"
                        text: mouse.modelData.title
                        subtext: mouse.own ? Tr.tr("Has its own settings") : Tr.tr("Like all others")
                        open: root.opened === mouse.modelData.name
                        onClicked: root.opened = mouse.open ? "" : mouse.modelData.name

                        Group {
                            first: true

                            ToggleRow {
                                text: Tr.tr("Its own settings")
                                checked: mouse.own !== null
                                onToggled: root.inputs.setApart(mouse.modelData, checked)
                            }
                            SliderRow {
                                visible: mouse.own !== null
                                icon: "mouse"
                                label: Tr.tr("Pointer speed")
                                value: (mouse.shown.speed + 1) / 2
                                valueLabel: `${Math.round(value * 100)}%`
                                onMoved: value => root.inputs.setOwn(mouse.modelData, { speed: Math.round(value * 40) / 20 - 1 })
                            }
                            ToggleRow {
                                visible: mouse.own !== null
                                text: Tr.tr("Pointer acceleration")
                                checked: Boolean(mouse.shown.precision)
                                onToggled: root.inputs.setOwn(mouse.modelData, { precision: checked })
                            }
                            ChoiceRow {
                                visible: mouse.own !== null
                                label: Tr.tr("Primary button")
                                choices: [{ text: Tr.tr("Left"), value: false }, { text: Tr.tr("Right"), value: true }]
                                value: Boolean(mouse.shown.leftHanded)
                                onPicked: value => root.inputs.setOwn(mouse.modelData, { leftHanded: value })
                            }
                            SliderRow {
                                visible: mouse.own !== null
                                icon: "tune"
                                label: Tr.tr("Scrolling speed")
                                value: (mouse.shown.scrollSpeed - 0.2) / 2.8
                                valueLabel: `${Math.round(value * 100)}%`
                                onMoved: value => root.inputs.setOwn(mouse.modelData, { scrollSpeed: Math.round((0.2 + value * 2.8) * 10) / 10 })
                            }
                            ChoiceRow {
                                visible: mouse.own !== null
                                label: Tr.tr("Scrolling direction")
                                choices: root.ways
                                value: Boolean(mouse.shown.naturalScroll)
                                onPicked: value => root.inputs.setOwn(mouse.modelData, { naturalScroll: value })
                            }
                            ChoiceRow {
                                visible: mouse.own !== null
                                label: Tr.tr("Scroll while a button is held")
                                choices: root.inputs.holdScrollChoices(mouse.modelData)
                                value: mouse.shown.holdScroll
                                onPicked: value => root.inputs.setOwn(mouse.modelData, { holdScroll: value })
                            }
                        }
                    }
                }
            }

            SectionHeader {
                text: Tr.tr("Mouse pointer")
            }
            PointerRow {}
            Switch {
                key: "hideTyping"
                icon.name: "keyboard"
                first: true
                text: Tr.tr("Hide the pointer while typing")
                subtext: Tr.tr("It comes back when the mouse moves. Not in a game or in full screen")
            }
            Choice {
                key: "hideResting"
                icon: "pointer"
                last: true
                label: Tr.tr("Hide the pointer when it rests")
                fallbackText: `${root.v.hideResting} s`
                choices: [{ text: Tr.tr("Never"), value: 0 }, { text: Tr.tr("After 3 seconds"), value: 3 }, { text: Tr.tr("After 10 seconds"), value: 10 }, { text: Tr.tr("After 30 seconds"), value: 30 }]
            }

            SectionHeader {
                visible: root.part !== ""
                text: Tr.tr("Related settings")
            }
            Related {
                to: "accessibility"
                icon: "accessibility"
                text: Tr.tr("Accessibility")
                subtext: Tr.tr("Text size, pointer, magnifier")
            }
        }

        Part {
            name: "touchpad"

            SectionHeader {
                visible: root.part === ""
                text: root.touchpadThere ? Tr.tr("Touchpad") : Tr.tr("Touchpad (none connected now)")
            }
            NoteText {
                text: root.part !== "" && !root.touchpadThere ? Tr.tr("This computer has no touchpad now. What you choose counts as soon as there is one.") : ""
            }
            Switch {
                key: "touchpad"
                icon.name: "touchpad"
                first: true
                enabled: root.touchpadThere
                text: Tr.tr("Touchpad")
            }
            Speed {
                key: "touchpadSpeed"
                enabled: root.touchpadThere
                icon: "mouse"
                label: Tr.tr("Pointer speed")
            }
            Switch {
                key: "tapClick"
                icon.name: "touch_app"
                text: Tr.tr("Tap to click")
            }
            Switch {
                key: "tapDrag"
                icon.name: "touch_app"
                text: Tr.tr("Tap twice and drag")
            }
            Choice {
                key: "twoFingerRight"
                icon: "touchpad"
                label: Tr.tr("Right-click")
                choices: [{ text: Tr.tr("Two fingers"), value: true }, { text: Tr.tr("Lower right corner"), value: false }]
            }
            Switch {
                key: "typingOff"
                icon.name: "keyboard"
                text: Tr.tr("Ignore it while typing")
            }
            Speed {
                key: "touchpadScroll"
                low: 0.1
                high: 1.5
                icon: "tune"
                label: Tr.tr("Scrolling speed")
            }
            Choice {
                key: "touchpadNatural"
                icon: "shuffle"
                label: Tr.tr("Scrolling direction")
                choices: root.ways
            }
            Choice {
                key: "threeFingers"
                icon: "swipe"
                label: Tr.tr("Three fingers to the side")
                choices: root.swipes
            }
            Choice {
                key: "fourFingers"
                icon: "swipe"
                last: true
                label: Tr.tr("Four fingers to the side")
                choices: root.swipes
            }
            Related {
                to: "touch"
                icon: "swipe"
                text: Tr.tr("Swipes & hot corners")
                subtext: Tr.tr("Up and down with three and four fingers, corners of the screen")
            }
        }

        Part {
            name: "pen"

            SectionHeader {
                visible: root.inputs?.touchThere ?? false
                text: Tr.tr("Touch screen")
            }
            ToggleRow {
                visible: root.inputs?.touchThere ?? false
                first: true
                last: true
                enabled: !root.inputs?.touchNeeded
                icon.name: "touch_app"
                text: Tr.tr("Touch screen")
                subtext: root.inputs?.touchNeeded ? Tr.tr("Stays on: there is no mouse, touchpad or keyboard to switch it on again") : Tr.tr("Off, it comes on by itself when no mouse, touchpad or keyboard is left")
                checked: root.inputs?.touchOn ?? true
                onToggled: root.inputs.setTouch(checked)
            }
        }

        Part {
            name: "typing"

            SectionHeader {
                visible: root.part === ""
                text: Tr.tr("Keyboard")
            }
            Choice {
                key: "repeatDelay"
                icon: "schedule"
                first: true
                label: Tr.tr("Repeat delay")
                fallbackText: `${root.v.repeatDelay} ms`
                choices: [{ text: Tr.tr("Short"), value: 250 }, { text: Tr.tr("Medium"), value: 400 }, { text: Tr.tr("Long"), value: 600 }, { text: Tr.tr("Very long"), value: 1000 }]
            }
            StepperRow {
                icon: "keyboard"
                label: Tr.tr("Repeat rate")
                subtext: Tr.tr("Characters per second")
                value: root.v.repeatRate ?? 35
                from: 5
                to: 80
                stepSize: 5
                onMoved: v => root.inputs.set("repeatRate", v)
            }
            TextFieldRow {
                visible: root.part !== ""
                icon: "keyboard"
                label: Tr.tr("Hold down a key here to test")
            }
            Switch {
                key: "numLock"
                icon.name: "keyboard"
                text: Tr.tr("Num Lock on after signing in")
            }
            ToggleRow {
                last: true
                icon.name: "keyboard"
                text: Tr.tr("Say when Caps Lock or Num Lock changes")
                checked: root.inputs?.lockKeysShown ?? true
                onToggled: root.inputs.showLockKeys(checked)
            }

            SectionHeader {
                visible: root.part !== ""
                text: Tr.tr("Related settings")
            }
            Related {
                visible: root.part !== "" && (SettingsKit.services?.deviceKeys?.available ?? false)
                to: "special-keys"
                icon: "keyboard"
                text: Tr.tr("Special keys")
                subtext: Tr.tr("What each key does, new keys, layout of each keyboard")
            }
            Related {
                to: "language"
                icon: "language"
                text: Tr.tr("Language & region")
                subtext: Tr.tr("Keyboard layouts and languages")
            }
        }

        Part {
            name: "pen"

            SectionHeader {
                visible: root.part === ""
                text: Tr.tr("Pen")
            }
            NoteText {
                text: root.part !== "" && root.inputs?.pens.length === 0 ? Tr.tr("No pen or drawing tablet is connected now. What you choose counts as soon as there is one.") : ""
            }
            Repeater {
                model: root.part !== "" ? root.inputs?.pens : []

                InfoRow {
                    required property string modelData

                    icon: "pen"
                    label: modelData
                    value: Tr.tr("Connected")
                }
            }
            Choice {
                key: "penLeft"
                first: true
                icon: "pen"
                label: Tr.tr("Writing hand")
                choices: [{ text: Tr.tr("Right"), value: false }, { text: Tr.tr("Left"), value: true }]
            }
            Choice {
                key: "penScreen"
                icon: "monitor"
                label: Tr.tr("Screen for the pen")
                fallbackText: root.v.penScreen ?? ""
                choices: [{ text: Tr.tr("All screens"), value: "" }, ...(SettingsKit.services?.displays?.list ?? []).map(s => ({ text: s.model || s.name, value: s.name }))]
            }
            Switch {
                key: "penRelative"
                last: true
                icon.name: "mouse"
                text: Tr.tr("Use the pen like a mouse")
                subtext: Tr.tr("The pointer moves from where it is, not to the place on the tablet")
            }
        }
    }
}
