// SPDX-License-Identifier: GPL-3.0-or-later
// From: os/installer/ui/Main.qml, moved as it was
import QtQuick

Column {
    required property var app

    spacing: 12

    Choice {
        fixed: true
        title: T.tr("What happened")
        text: T.tr(app.fault.text)
        chosen: true
        mark: "!"
    }
    Choice {
        fixed: true
        title: T.tr("Your disks")
        text: T.tr(app.fault.changes)
    }
    Choice {
        fixed: true
        visible: Boolean(app.told?.id)
        title: app.told?.sent ? T.tr("The report was sent, number %1", app.told.id) : T.tr("The report goes out as soon as there is internet, number %1", app.told?.id ?? "")

        Small {
            y: 8
            text: T.tr(sentBytes.visible ? "Hide it" : app.told?.sent ? "See what was sent" : "See what will be sent")
            onClicked: sentBytes.visible = !sentBytes.visible
        }
        Words {
            id: sentBytes

            y: 56
            visible: false
            width: parent.width
            text: app.told?.body ?? ""
            textFormat: Text.PlainText
            color: "#a5a5aa"
            font.pixelSize: 14
        }
    }
    HandOut {
        width: parent.width
        wait: app.report ? "" : T.tr("One moment")
        warning: T.tr("The text below goes to a public box on the internet that forgets it after some hours. Nothing else is sent.")
        said: app.reportSaid
        sticks: app.sticks
        onFindSticks: app.findSticks()
        onSave: where => app.saveReport(where)
        onSend: app.sendReport()
    }
    Choice {
        fixed: true
        visible: app.report !== ""
        title: T.tr("What is saved or sent, without names and numbers of yours")
        text: app.report
    }
}
