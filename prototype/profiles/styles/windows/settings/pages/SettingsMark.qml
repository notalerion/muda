// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

import ".."

// The picture of a kind of device: the private Windows one, else the outline
Item {
    id: root

    property var page: null
    property string name: ""
    property string picture: ""
    readonly property string source: root.picture === "" ? "" : String(root.page?.kit?.devicePicture(root.picture) ?? "")

    width: 20
    height: parent?.height ?? 20

    Image {
        anchors.centerIn: parent
        width: 18
        height: 18
        source: root.source
        sourceSize: Qt.size(36, 36)
        mipmap: true
    }
    SettingsIcon {
        anchors.centerIn: parent
        opacity: root.source === "" ? 1 : 0
        size: 16
        name: root.page?.kit?.icon(root.name) ?? ""
        color: root.page?.kit?.fg ?? "#ffffff"
    }
}
