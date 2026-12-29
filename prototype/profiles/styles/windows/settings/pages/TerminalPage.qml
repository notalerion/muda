// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

Page {
    id: root

    readonly property var term: root.services?.terminal ?? null

    Component.onCompleted: root.term?.load()

    Label {
        page: root
        visible: root.term?.entry && !root.term.enabled
        soft: true
        text: root.tr("The look of the terminal is not in use")
    }
    Expander {
        page: root
        enabled: Boolean(root.term?.enabled)
        icon: "terminal"
        title: root.tr("Appearance")
        sub: root.tr("Text size, transparency and margins")
        open: true

        InnerSlider {
            page: root
            title: root.tr("Text size")
            from: 8
            to: 24
            unit: " pt"
            value: Math.round(root.term?.value("fontSize") ?? 12)
            onPicked: v => root.term.set("fontSize", v)
        }
        InnerSlider {
            page: root
            title: root.tr("Background opacity")
            from: 50
            to: 100
            unit: "%"
            value: Math.round((root.term?.value("backgroundOpacity") ?? 1) * 100)
            onPicked: v => root.term.set("backgroundOpacity", v / 100)
        }
        InnerSlider {
            page: root
            title: root.tr("Margin")
            from: 0
            to: 32
            unit: " px"
            value: root.term?.value("padding") ?? 10
            onPicked: v => root.term.set("padding", v)
        }
    }
    SwitchRow {
        page: root
        enabled: Boolean(root.term?.enabled)
        title: root.tr("Cursor trail")
        sub: root.tr("The cursor glides to its new place")
        on: root.term?.value("cursorTrail") === true
        onMoved: on => root.term.set("cursorTrail", on)
    }
    ComboRow {
        page: root
        enabled: Boolean(root.term?.enabled)
        title: root.tr("Lines kept")
        sub: root.tr("How far back you can scroll")
        choices: [1000, 5000, 20000, 50000, 100000].map(n => ({ value: n, text: n.toLocaleString(Qt.locale(), "f", 0) }))
        value: root.term?.value("scrollbackLines") ?? 20000
        onPicked: v => root.term.set("scrollbackLines", v)
    }
    LinkRow {
        page: root
        icon: "default_apps"
        title: root.tr("Default terminal")
        sub: root.tr("The program that opens")
        onOpened: {
            root.sys.openedRole = "terminal";
            root.go(1046, -1);
        }
    }
}
