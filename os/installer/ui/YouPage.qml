// SPDX-License-Identifier: GPL-3.0-or-later
// From: os/installer/ui/Main.qml, moved as it was
import QtQuick

Column {
    required property var app

    spacing: 16

    Field { label: T.tr("Your name"); value: app.name; onTyped: t => app.name = t }
    Wrong { wrong: app.wrong; fields: ["name"] }
    Row {
        width: parent.width
        spacing: 16

        Field { id: first; width: (parent.width - 16) / 2; label: T.tr("Password"); hint: T.tr("Keyboard: %1", app.keyboardName); secret: true; value: app.password; onTyped: t => app.password = t }
        Field { width: first.width; label: T.tr("Password again"); secret: true; value: app.again; onTyped: t => app.again = t }
    }
    Wrong { wrong: app.wrong; fields: ["password", "again"] }
    Row {
        visible: app.locked && app.ownPassword
        width: parent.width
        spacing: 16

        Field { width: first.width; label: T.tr("Password for the disk"); hint: T.tr("Keyboard: %1", app.keyboardName); secret: true; value: app.diskPassword; onTyped: t => app.diskPassword = t }
        Field { width: first.width; label: T.tr("Disk password again"); secret: true; value: app.diskAgain; onTyped: t => app.diskAgain = t }
    }
    Wrong { wrong: app.wrong; fields: ["disk", "diskAgain"] }
}
