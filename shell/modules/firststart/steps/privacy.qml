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
    readonly property string now: !page.privacy.recent.on ? "strict" : page.privacy.recent.days > 0 && page.privacy.recent.days <= 30 ? "balanced" : "open"

    spacing: 8
    Component.onCompleted: {
        page.start.all.diagnostics.loadAlone();
        page.privacy.loadRecent();
        page.privacy.loadAccess();
    }

    function leave(): void {
        page.start.all.diagnostics.heardAlone();
    }

    function set(level: string): void {
        page.privacy.setRecent(level !== "strict");
        if (level !== "strict")
            page.privacy.setRecentDays(level === "balanced" ? 30 : -1);
        for (const kind of ["camera", "microphone"])
            page.privacy.setOff(kind, level === "strict");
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
            chosen: page.now === modelData.id
            onClicked: page.set(modelData.id)
        }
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
