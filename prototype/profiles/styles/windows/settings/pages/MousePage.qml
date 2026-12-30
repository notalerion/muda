// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

Page {
    id: root

    readonly property var inputs: root.services?.inputs ?? null
    readonly property var v: root.inputs?.values ?? ({})

    Component.onCompleted: root.services?.access?.load()

    ComboRow {
        page: root
        icon: "mouse"
        title: root.tr("Primary mouse button")
        choices: [{ text: root.tr("Left"), value: false }, { text: root.tr("Right"), value: true }]
        value: Boolean(root.v.leftHanded)
        onPicked: value => root.inputs.set("leftHanded", value)
    }
    LevelRow {
        page: root
        icon: "pointer"
        title: root.tr("Mouse pointer speed")
        level: ((root.v.speed ?? 0) + 1) / 2
        onMoved: level => root.inputs.set("speed", Math.round(level * 40) / 20 - 1)
    }
    SwitchRow {
        page: root
        icon: "speed"
        title: root.tr("Enhance pointer precision")
        sub: root.tr("The pointer goes further when the mouse moves fast")
        on: Boolean(root.v.precision)
        onMoved: on => root.inputs.set("precision", on)
    }

    Heading {
        page: root
        text: root.tr("Mouse pointer")
    }
    Loader {
        width: root.width
        source: root.services?.access?.pointerPicker ?? ""
        onLoaded: {
            item.access = root.services.access;
            item.tr = text => root.tr(text);
            item.fg = Qt.binding(() => root.kit?.fg ?? "#ffffff");
            item.sub = Qt.binding(() => root.kit?.subfg ?? "#c8c8c8");
            item.tile = Qt.binding(() => root.kit?.cardColor ?? "#2b2b2b");
            item.line = Qt.binding(() => root.kit?.cardBorderColor ?? "#353535");
            item.accent = Qt.binding(() => root.kit?.accent ?? "#4cc2ff");
            item.face = Qt.binding(() => root.kit?.fontFamily ?? "");
        }
    }

    Heading {
        page: root
        text: root.tr("Scrolling")
    }
    LevelRow {
        page: root
        icon: "tune"
        title: root.tr("Scrolling speed")
        level: ((root.v.scrollSpeed ?? 1) - 0.2) / 2.8
        onMoved: level => root.inputs.set("scrollSpeed", Math.round((0.2 + level * 2.8) * 10) / 10)
    }
    ComboRow {
        page: root
        title: root.tr("Scrolling direction")
        choices: [{ text: root.tr("Down motion scrolls down"), value: false }, { text: root.tr("Down motion scrolls up"), value: true }]
        value: Boolean(root.v.naturalScroll)
        onPicked: value => root.inputs.set("naturalScroll", value)
    }

    Heading {
        page: root
        text: root.tr("Double-click")
    }
    ComboRow {
        page: root
        title: root.tr("Double-click speed")
        sub: root.tr("Programs that are open take it when they start again")
        choices: [{ text: root.tr("Slow"), value: 700 }, { text: root.tr("Medium"), value: 500 }, { text: root.tr("Normal"), value: 400 }, { text: root.tr("Fast"), value: 250 }]
        value: root.v.doubleClick
        otherText: `${root.v.doubleClick} ms`
        onPicked: value => root.inputs.set("doubleClick", value)
    }

    Heading {
        page: root
        text: root.tr("Related settings")
    }
    LinkRow {
        page: root
        icon: "accessibility"
        title: root.tr("Accessibility")
        sub: root.tr("Text size, pointer, magnifier")
        onOpened: root.go(1009, -1)
    }
}
