// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import qs.modules.nexus
import qs.modules.nexus.common

// The look of the terminal, for the styles without a page of their own
PageBase {
    id: root

    readonly property var term: SettingsKit.services?.terminal ?? null
    readonly property bool able: root.term?.enabled ?? false

    title: Tr.tr("Terminal")
    isSubPage: true
    Component.onCompleted: root.term?.load()

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        NoteText {
            text: root.term?.entry && !root.able ? Tr.tr("The look of the terminal is not in use") : ""
        }

        SectionHeader {
            first: true
            text: Tr.tr("Appearance")
        }

        StepperRow {
            first: true
            enabled: root.able
            label: Tr.tr("Text size")
            value: Math.round(root.term?.value("fontSize") ?? 12)
            from: 8
            to: 24
            onMoved: v => root.term.set("fontSize", v)
        }

        StepperRow {
            enabled: root.able
            label: Tr.tr("Background opacity")
            subtext: Tr.tr("In percent. Less shows the wallpaper through")
            value: Math.round((root.term?.value("backgroundOpacity") ?? 1) * 100)
            from: 50
            to: 100
            stepSize: 5
            onMoved: v => root.term.set("backgroundOpacity", v / 100)
        }

        StepperRow {
            last: true
            enabled: root.able
            label: Tr.tr("Margin")
            value: root.term?.value("padding") ?? 10
            from: 0
            to: 32
            stepSize: 2
            onMoved: v => root.term.set("padding", v)
        }

        SectionHeader {
            text: Tr.tr("Behaviour")
        }

        ToggleRow {
            first: true
            enabled: root.able
            text: Tr.tr("Cursor trail")
            subtext: Tr.tr("The cursor glides to its new place")
            checked: root.term?.value("cursorTrail") === true
            onToggled: root.term.set("cursorTrail", checked)
        }

        PickRow {
            last: true
            enabled: root.able
            page: root
            icon: "history"
            label: Tr.tr("Lines kept")
            choices: [1000, 5000, 20000, 50000, 100000].map(n => ({ text: n.toLocaleString(Qt.locale(), "f", 0), value: n }))
            value: root.term?.value("scrollbackLines") ?? 20000
            onPicked: value => root.term.set("scrollbackLines", value)
        }
    }
}
