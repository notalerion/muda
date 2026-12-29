// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

Page {
    id: root

    readonly property var inputs: root.services?.inputs ?? null
    readonly property var v: root.inputs?.values ?? ({})

    Component.onCompleted: root.inputs?.look()

    Label {
        page: root
        visible: (root.inputs?.pens.length ?? 0) === 0
        soft: true
        bottomPadding: 8
        text: root.tr("No pen or drawing tablet is connected now. What you choose counts as soon as there is one.")
    }
    Repeater {
        model: root.inputs?.pens ?? []

        ValueRow {
            required property string modelData

            page: root
            icon: "pen"
            title: modelData
            value: root.tr("Connected")
        }
    }
    ComboRow {
        page: root
        icon: "pen"
        title: root.tr("Choose which hand you write with")
        choices: [{ text: root.tr("Right hand"), value: false }, { text: root.tr("Left hand"), value: true }]
        value: Boolean(root.v.penLeft)
        onPicked: value => root.inputs.set("penLeft", value)
    }
    ComboRow {
        page: root
        icon: "monitor"
        title: root.tr("Screen for the pen")
        choices: [{ text: root.tr("All screens"), value: "" }, ...(root.services?.displays?.list ?? []).map(s => ({ text: s.model || s.name, value: s.name }))]
        value: root.v.penScreen ?? ""
        otherText: root.v.penScreen ?? ""
        onPicked: value => root.inputs.set("penScreen", value)
    }
    SwitchRow {
        page: root
        title: root.tr("Use the pen like a mouse")
        sub: root.tr("The pointer moves from where it is, not to the place on the tablet")
        on: Boolean(root.v.penRelative)
        onMoved: on => root.inputs.set("penRelative", on)
    }
}
