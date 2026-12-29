// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

import QtQuick.Effects

Item {
    id: root

    property string source: ""
    readonly property bool ready: picture.status === Image.Ready

    Image {
        id: picture

        anchors.fill: parent
        source: root.source
        sourceSize.width: 200
        sourceSize.height: 200
        fillMode: Image.PreserveAspectCrop
        visible: false
    }
    Rectangle {
        id: circle

        anchors.fill: parent
        radius: width / 2
        layer.enabled: true
        visible: false
    }
    MultiEffect {
        anchors.fill: parent
        visible: root.ready
        source: picture
        maskEnabled: true
        maskSource: circle
    }
}
