// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

Page {
    id: root

    readonly property var inputs: root.services?.inputs ?? null
    readonly property var v: root.inputs?.values ?? ({})

    LevelRow {
        page: root
        icon: "keyboard"
        title: root.tr("Repeat rate")
        level: ((root.v.repeatRate ?? 35) - 5) / 75
        onMoved: level => root.inputs.set("repeatRate", Math.round(5 + level * 75))
    }
    ComboRow {
        page: root
        icon: "schedule"
        title: root.tr("Repeat delay")
        sub: root.tr("How long a key is held before it repeats")
        choices: [{ text: root.tr("Short"), value: 250 }, { text: root.tr("Medium"), value: 400 }, { text: root.tr("Long"), value: 600 }, { text: root.tr("Very long"), value: 1000 }]
        value: root.v.repeatDelay
        otherText: `${root.v.repeatDelay} ms`
        onPicked: value => root.inputs.set("repeatDelay", value)
    }
    Card {
        page: root

        TextBox {
            page: root
            width: parent.width
            hint: root.tr("Hold down a key here to test")
        }
    }
    SwitchRow {
        page: root
        title: root.tr("Num Lock on after signing in")
        on: Boolean(root.v.numLock)
        onMoved: on => root.inputs.set("numLock", on)
    }

    Heading {
        page: root
        text: root.tr("Related settings")
    }
    LinkRow {
        page: root
        visible: root.services?.deviceKeys?.available ?? false
        icon: "keyboard"
        title: root.tr("Special keys")
        sub: root.tr("What each key does, new keys, layout of each keyboard")
        onOpened: root.go(1086, -1)
    }
    LinkRow {
        page: root
        icon: "globe"
        title: root.tr("Language & region")
        sub: root.tr("Keyboard layouts and languages")
        onOpened: root.go(1007, -1)
    }
}
