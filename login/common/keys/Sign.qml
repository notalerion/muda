// SPDX-License-Identifier: GPL-3.0-or-later
// From: login/windows/Icon.qml, with the pictures of this folder
import QtQuick
import QtQuick.Effects

Item {
    id: root

    property string picture: ""
    property color ink: "#ffffff"

    height: width

    Image {
        id: drawn

        anchors.fill: parent
        visible: false
        source: root.picture !== "" ? Qt.resolvedUrl(`${root.picture}.svg`) : ""
        sourceSize: Qt.size(Math.round(width * Screen.devicePixelRatio), Math.round(height * Screen.devicePixelRatio))
    }
    MultiEffect {
        anchors.fill: drawn
        source: drawn
        brightness: 1
        colorization: 1
        colorizationColor: root.ink
    }
}
