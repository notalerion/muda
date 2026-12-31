// SPDX-License-Identifier: GPL-3.0-or-later
// From: os/installer/ui/Main.qml, moved as it was
import QtQuick

Column {
    required property var app

    spacing: 12

    Choice {
        visible: !app.custom
        title: T.tr(app.second ? "Lock both disks" : "Lock the system")
        text: T.tr("You type a password when the PC starts.") + (app.second ? " " + T.tr("Disk 2 then opens by itself.") : app.beside ? " " + T.tr("What is there now stays as it is.") : "")
        chosen: app.lock === "all"
        onPicked: app.lock = "all"
    }
    Choice {
        visible: app.second && !app.custom
        title: T.tr("Lock only Disk 2")
        text: T.tr("The PC starts without asking. Your projects open with the password.")
        chosen: app.lock === "second"
        onPicked: app.lock = "second"
    }
    Choice {
        visible: !app.custom
        title: T.tr("Do not lock")
        text: T.tr("Starts without asking. Anybody with the disk can read your files.")
        chosen: app.lock === "none"
        onPicked: app.lock = "none"
    }
    Item {
        visible: app.locked
        width: parent.width
        height: 60

        Words {
            anchors.verticalCenter: parent.verticalCenter
            text: T.tr("Password for the disk")
        }
        Pick {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            options: [T.tr("Same as sign-in"), T.tr("Its own")]
            at: app.ownPassword ? 1 : 0
            onPicked: i => app.ownPassword = i === 1
        }
    }
    Words {
        visible: app.locked
        width: parent.width
        text: (app.once ? T.tr("You type it once, when the PC starts, and the desktop opens.") + " " : "") + T.tr("You also get a recovery key. Without the password or the key, nobody can open the disk, not even you.")
        color: "#a5a5aa"
    }
}
