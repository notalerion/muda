// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import ".."

// Picture of a Bluetooth device: see Page.devicePicture, or a line icon
Item {
    id: root

    property var page: null
    // The kind that BlueZ gives, such as audio-headphones
    property string kind: ""
    property string name: ""
    // For a kind without a picture
    readonly property string line: {
        const table = [["head", "headphones"], ["audio", "speaker"], ["phone", "phone"], ["keyboard", "keyboard"], ["mouse", "mouse"], ["gaming", "games"],
            ["tablet", "edit"], ["camera", "camera"], ["computer", "laptop"], ["video", "monitor"]];
        return table.find(t => root.kind.includes(t[0]))?.[1] ?? "bluetooth";
    }
    readonly property string picture: root.page?.devicePicture(`${root.kind} ${root.name}`, "") ?? ""

    width: 32
    height: 32

    Image {
        anchors.fill: parent
        sourceSize.width: 64
        sourceSize.height: 64
        fillMode: Image.PreserveAspectFit
        source: root.picture
    }
    SettingsIcon {
        anchors.centerIn: parent
        visible: root.picture === ""
        size: 20
        name: root.line
        color: root.page?.kit?.fg ?? "#ffffff"
    }
}
