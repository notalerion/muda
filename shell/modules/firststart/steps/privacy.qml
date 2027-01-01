// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import Caelestia.I18n
import qs.modules.firststart
import qs.modules.look

Column {
    id: page

    required property FirstStart start
    readonly property var privacy: page.start.all.privacy

    spacing: 8
    Component.onCompleted: {
        page.start.all.diagnostics.loadAlone();
        page.privacy.loadRecent();
        page.privacy.loadAccess();
    }

    function leave(): void {
        page.start.all.diagnostics.heardAlone();
    }

    Repeater {
        model: [
            { id: "open", title: Tr.tr("Comfortable"), sub: Tr.tr("Files you opened are remembered. Programs ask for the camera and the microphone") },
            { id: "balanced", title: Tr.tr("Balanced"), sub: Tr.tr("Files you opened are forgotten after 30 days. Programs ask for the camera and the microphone") },
            { id: "strict", title: Tr.tr("Strict"), sub: Tr.tr("Nothing you open is remembered. No camera or microphone for programs that ask the desktop") }
        ]

        LookRow {
            required property var modelData

            width: parent.width
            implicitHeight: 76
            title: modelData.title
            sub: modelData.sub
            chosen: page.privacy.level === modelData.id
            onClicked: page.privacy.setLevel(modelData.id)
        }
    }

    LookRow {
        width: parent.width
        implicitHeight: 76
        toggle: true
        title: Tr.tr("Show the weather")
        sub: Tr.tr("Asks open-meteo.com each hour, for the city that ipwho.is guesses from your internet address")
        chosen: page.start.all.internet.on.weather
        onClicked: page.start.all.internet.choose("weather", !page.start.all.internet.on.weather)
    }

    Loader {
        width: parent.width
        active: page.start.all.diagnostics.aloneKnown
        sourceComponent: Column {
            spacing: 8

            LookRow {
                width: parent.width
                toggle: true
                title: page.start.all.diagnostics.aloneTitle
                chosen: page.start.all.diagnostics.sendsAlone
                onClicked: page.start.all.diagnostics.setSendsAlone(!page.start.all.diagnostics.sendsAlone)
            }
            LookText {
                width: parent.width
                topPadding: 8
                soft: true
                font.pixelSize: 12
                text: page.start.all.diagnostics.aloneText
            }
            LookText {
                width: parent.width
                visible: page.start.all.diagnostics.aloneLost
                font.pixelSize: 12
                text: page.start.all.diagnostics.message
            }
        }
    }
}
