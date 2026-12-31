// SPDX-License-Identifier: GPL-3.0-or-later
// From: os/installer/ui/Main.qml, moved as it was
import QtQuick

Column {
    id: list

    required property var app

    function flip(id: string): void {
        app.choices = app.choices.includes(id) ? app.choices.filter(c => c !== id) : [...app.choices, id];
    }

    spacing: 10

    Choice {
        fixed: true
        title: T.tr("Always there")
        text: T.tr("LibreWolf (protected browser), Files, Terminal, Photos, Video, Calculator, Kate and Zed")
    }
    Repeater {
        model: app.offers

        Choice {
            required property var modelData

            title: T.tr(modelData.name)
            text: T.tr(modelData.text)
            many: true
            chosen: app.choices.includes(modelData.id)
            onPicked: list.flip(modelData.id)
        }
    }
}
