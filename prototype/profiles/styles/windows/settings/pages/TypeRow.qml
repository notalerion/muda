// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

// A file type or link type, and the app that opens it
Column {
    id: root

    property var page: null
    property var type: null
    readonly property var app: root.page?.sys?.app(root.type?.app ?? "") ?? null

    signal opened

    width: root.page?.width ?? 0
    spacing: 6
    topPadding: 10

    Label {
        page: root.page
        width: parent.width
        text: (root.type?.ends ?? []).join("  ")
    }
    AppRow {
        page: root.page
        leads: true
        arrow: false
        picture: root.app?.picture ?? ""
        title: root.app?.name ?? root.page?.tr("Choose a default") ?? ""
        sub: root.type?.type ?? ""
        onOpened: root.opened()

        PushButton {
            page: root.page
            text: root.page?.tr("Change") ?? ""
            onClicked: root.opened()
        }
    }
}
