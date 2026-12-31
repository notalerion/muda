// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

Page {
    id: root

    readonly property var inputs: root.services?.inputs ?? null
    readonly property var v: root.inputs?.values ?? ({})
    readonly property bool there: (root.inputs?.touchpads.length ?? 0) > 0
    readonly property var swipes: [{ text: root.tr("Switch programs"), value: "programs" }, { text: root.tr("Switch desktops"), value: "desktops" }, { text: root.tr("Nothing"), value: "nothing" }]

    Component.onCompleted: root.inputs?.look()

    Label {
        page: root
        visible: !root.there
        soft: true
        bottomPadding: 8
        text: root.tr("This computer has no touchpad now. What you choose counts as soon as there is one.")
    }

    SwitchRow {
        page: root
        icon: "touchpad"
        title: root.tr("Touchpad")
        enabled: root.there
        on: Boolean(root.v.touchpad)
        onMoved: on => root.inputs.set("touchpad", on)
    }

    Heading {
        page: root
        text: root.tr("Gestures & interaction")
    }
    LevelRow {
        page: root
        icon: "pointer"
        title: root.tr("Cursor speed")
        enabled: root.there
        level: ((root.v.touchpadSpeed ?? 0) + 1) / 2
        onMoved: level => root.inputs.set("touchpadSpeed", Math.round(level * 40) / 20 - 1)
    }
    SwitchRow {
        page: root
        title: root.tr("Tap with a single finger to single-click")
        on: Boolean(root.v.tapClick)
        onMoved: on => root.inputs.set("tapClick", on)
    }
    SwitchRow {
        page: root
        title: root.tr("Tap twice and drag to multi-select")
        on: Boolean(root.v.tapDrag)
        onMoved: on => root.inputs.set("tapDrag", on)
    }
    ComboRow {
        page: root
        title: root.tr("Right-click")
        choices: [{ text: root.tr("Press with two fingers"), value: true }, { text: root.tr("Press the lower right corner"), value: false }]
        value: Boolean(root.v.twoFingerRight)
        onPicked: value => root.inputs.set("twoFingerRight", value)
    }
    SwitchRow {
        page: root
        title: root.tr("Ignore the touchpad while typing")
        on: Boolean(root.v.typingOff)
        onMoved: on => root.inputs.set("typingOff", on)
    }

    Heading {
        page: root
        text: root.tr("Scroll & zoom")
    }
    LevelRow {
        page: root
        title: root.tr("Scrolling speed")
        level: ((root.v.touchpadScroll ?? 0.3) - 0.1) / 1.4
        onMoved: level => root.inputs.set("touchpadScroll", Math.round((0.1 + level * 1.4) * 20) / 20)
    }
    ComboRow {
        page: root
        title: root.tr("Scrolling direction")
        choices: [{ text: root.tr("Down motion scrolls up"), value: true }, { text: root.tr("Down motion scrolls down"), value: false }]
        value: Boolean(root.v.touchpadNatural)
        onPicked: value => root.inputs.set("touchpadNatural", value)
    }

    Heading {
        page: root
        text: root.tr("Swipes to the left and right")
    }
    ComboRow {
        page: root
        title: root.tr("Three-finger gestures")
        choices: root.swipes
        value: root.v.threeFingers
        onPicked: value => root.inputs.set("threeFingers", value)
    }
    ComboRow {
        page: root
        title: root.tr("Four-finger gestures")
        choices: root.swipes
        value: root.v.fourFingers
        onPicked: value => root.inputs.set("fourFingers", value)
    }
    LinkRow {
        page: root
        icon: "touchpad"
        title: root.tr("Swipes & hot corners")
        sub: root.tr("Up and down with three and four fingers, corners of the screen")
        onOpened: root.go(1132, -1)
    }
}
