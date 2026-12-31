// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import Caelestia.I18n
import qs.modules.firststart
import qs.modules.look

Column {
    id: page

    required property FirstStart start

    spacing: 8

    Repeater {
        model: [
            { title: Tr.tr("Find anything"), sub: Tr.tr("Press the Super key and write") },
            { title: Tr.tr("All shortcuts"), sub: Tr.tr("A list to look up and to change"), run: () => page.start.all.shortcuts.show() },
            { title: Tr.tr("Settings"), sub: Tr.tr("Everything from here, and more"), run: () => page.start.all.session.openSettings("") }
        ]

        LookRow {
            required property var modelData

            width: parent.width
            marks: false
            title: modelData.title
            sub: modelData.sub
            onClicked: modelData.run?.()
        }
    }
    LookText {
        visible: page.start.service.programsText !== ""
        width: parent.width
        topPadding: 8
        soft: true
        font.pixelSize: 12
        maximumLineCount: 3
        elide: Text.ElideRight
        color: page.start.service.error ? Look.bad : Look.subfg
        text: Tr.tr("Programs: %1").arg(page.start.service.programsText)
    }
}
