// SPDX-License-Identifier: GPL-3.0-or-later
// From: os/installer/ui/Main.qml, moved as it was
import QtQuick

Column {
    required property var app

    spacing: 12

    Choice {
        fixed: true
        visible: app.keepsWindows
        title: T.tr("Muda or Windows")
        text: T.tr("A menu asks you at every start. Windows is as it was.")
    }
    Choice {
        fixed: true
        visible: app.locked
        title: T.tr(app.custom || app.lock === "all" ? "First the password of the disk" : "Disk 2 is locked")
        text: T.tr(app.custom || app.lock === "all" ? "The PC asks for it before anything else." : "It asks for its password when you open it.") + " " + T.tr("Keep the recovery key in a safe place, not in this PC.")
    }
    Choice {
        fixed: true
        title: T.tr(app.once ? "Then the desktop opens" : app.locked && (app.custom || app.lock === "all") ? "Then sign in" : "Sign in")
        text: T.tr("At the first start you choose how Muda looks.")
    }
    Choice {
        fixed: true
        visible: app.later.length > 0
        title: T.tr("Still to come")
        text: app.later.map(t => T.tr(t)).join("\n")
    }
}
