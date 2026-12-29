// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

Page {
    id: root

    Component.onCompleted: root.services?.accounts?.refresh()

    AccountHeader { page: root }

    Heading {
        page: root
        topPadding: 0
        text: root.tr("Account settings")
    }
    LinkRow {
        page: root
        icon: "contact_card"
        title: root.tr("Your info")
        sub: root.tr("Picture, name, email")
        onOpened: root.go(1065, -1)
    }
    LinkRow {
        page: root
        icon: "key"
        title: root.tr("Sign-in options")
        sub: root.tr("Password, automatic sign-in, when to lock")
        onOpened: root.go(1058, -1)
    }
    LinkRow {
        page: root
        icon: "cloud_backup"
        title: root.tr("Backup")
        sub: root.services?.care?.target ? root.services.care.sentence : root.tr("Back up your files, restore, previous versions")
        onOpened: root.go(1103, -1)
    }
    LinkRow {
        page: root
        icon: "people_add"
        title: root.tr("Other users")
        sub: root.tr("Add, change and remove accounts of this device")
        onOpened: root.go(1066, -1)
    }
    LinkRow {
        page: root
        icon: "lock"
        title: root.tr("Lock now")
        sub: root.tr("Your apps stay open")
        onOpened: root.services.session.lock()
    }
}
