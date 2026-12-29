// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import ".."

// A coloured picture of the navigation, or the line icon where the kit has no picture
Item {
    id: root

    property var page: null
    property string name: ""
    property int size: 20

    readonly property string picture: typeof root.page?.kit?.navPicture === "function" ? String(root.page.kit.navPicture(root.name) ?? "") : ""

    width: root.size
    height: root.size

    Image {
        anchors.fill: parent
        visible: root.picture !== ""
        source: root.picture
        sourceSize.width: root.size * 2
        sourceSize.height: root.size * 2
        fillMode: Image.PreserveAspectFit
    }

    SettingsIcon {
        anchors.centerIn: parent
        opacity: root.picture === "" ? 1 : 0
        name: root.page?.kit?.icon(root.name === "network" ? "wifi" : root.name) ?? ""
        size: root.size
        color: root.page?.kit?.accent ?? "#4cc2ff"
    }
}
