// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

// Big round picture, name, what kind of account it is
Item {
    id: root

    property var page: null
    readonly property var user: root.page?.services?.system ?? null
    readonly property var me: root.page?.services?.accounts?.me ?? null

    width: root.page?.width ?? 0
    height: 122

    Face {
        id: face

        picture: root.page?.sys?.avatar ?? ""
    }
    Column {
        x: 116
        width: parent.width - x
        anchors.verticalCenter: face.verticalCenter
        spacing: 2

        Label {
            page: root.page
            width: parent.width
            text: root.me?.fullName || root.user?.displayName || root.user?.user || ""
            font.pixelSize: 18
            font.capitalization: Font.AllUppercase
        }
        Label {
            page: root.page
            width: parent.width
            text: root.me?.email || root.page?.tr("Local account") || ""
            soft: true
        }
        Label {
            page: root.page
            visible: root.me !== null
            text: (root.me?.admin ? root.page?.tr("Administrator") : root.page?.tr("Standard user")) ?? ""
            soft: true
        }
    }
}
