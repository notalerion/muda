// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

Page {
    id: root

    readonly property var user: root.services?.system ?? null

    Item {
        width: root.width
        height: 122

        Face {
            id: face

            picture: root.sys?.avatar ?? ""
        }
        Column {
            x: 116
            width: parent.width - x
            anchors.verticalCenter: face.verticalCenter
            spacing: 2

            Label {
                page: root
                width: parent.width
                text: root.user?.displayName || root.user?.user || ""
                font.pixelSize: 18
            }
            Label {
                page: root
                text: root.tr("Local account")
            }
            Label {
                page: root
                text: root.user?.user ?? ""
                soft: true
            }
        }
    }

    Heading {
        page: root
        topPadding: 0
        text: root.tr("Account settings")
    }
    LinkRow {
        page: root
        visible: Boolean(root.sys?.hasTool("kcm_users"))
        external: true
        icon: "person"
        title: root.tr("Your info")
        sub: root.tr("Picture, name, password")
        onOpened: root.sys.openTool("kcm_users")
    }
    LinkRow {
        page: root
        icon: "key"
        title: root.tr("Sign-in options")
        sub: root.tr("Password, when to lock")
        onOpened: root.go(1058, -1)
    }
    LinkRow {
        page: root
        icon: "lock"
        title: root.tr("Lock now")
        sub: root.tr("Your apps stay open")
        onOpened: root.services.session.lock()
    }
}
