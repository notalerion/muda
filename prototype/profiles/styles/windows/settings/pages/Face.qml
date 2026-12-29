// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

// The user's picture, or the grey person of a new account; same shape as in the navigation
Rectangle {
    id: root

    property string picture: ""

    width: 100
    height: 100
    radius: width / 2
    color: "#ffffff"

    Rectangle {
        x: root.width * 0.333
        y: root.width * 0.183
        width: root.width * 0.333
        height: width
        radius: width / 2
        color: "#868686"
        visible: !photo.ready
    }
    Rectangle {
        x: root.width * 0.267
        y: root.width * 0.55
        width: root.width * 0.483
        height: root.width * 0.25
        topLeftRadius: 6
        topRightRadius: 6
        bottomLeftRadius: height
        bottomRightRadius: height
        color: "#868686"
        visible: !photo.ready
    }
    RoundPicture {
        id: photo

        anchors.fill: parent
        source: root.picture
    }
}
