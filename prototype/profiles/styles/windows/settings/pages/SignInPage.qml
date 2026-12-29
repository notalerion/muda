// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

Page {
    id: root

    Heading {
        page: root
        topPadding: 0
        text: root.tr("Ways to sign in")
    }
    LinkRow {
        page: root
        external: true
        icon: "key"
        title: root.tr("Password")
        sub: root.tr("Change your password in a terminal")
        onOpened: root.services.session.changePassword()
    }

    Heading {
        page: root
        text: root.tr("Additional settings")
    }
    LockRows { page: root }
}
