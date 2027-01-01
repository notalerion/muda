// SPDX-License-Identifier: GPL-3.0-or-later
// From: default/Picture.qml and nothing/Picture.qml: the icon of a program or a picture of it, and the large icon where there is none. A style draws round it
import QtQuick
import Quickshell.Widgets

ClippingRectangle {
    id: root

    property string source: ""
    property bool icon: true
    property string letter: ""          // the name, for a program without icon
    property string instead: ""         // the icon, large, when there is no picture
    property bool fill: false           // a picture may be cut to fill its place
    property int fadeTime: 0

    // A picture of a program instead of an icon: which one, loaded through the engine
    property var model: null
    property string shotOf: ""
    property int shotIndex: 0
    property string shotSize: "small"
    readonly property string shown: shotOf ? shot.url : source
    property alias image: image
    readonly property bool empty: image.status !== Image.Ready && other.status !== Image.Ready

    ShotSource {
        id: shot

        store: root.model
        app: root.shotOf
        index: root.shotIndex
        size: root.shotSize
    }

    Image {
        id: image

        anchors.fill: parent
        asynchronous: !String(source).startsWith("image:")    // theme icons are not safe in the thread of the pictures
        source: root.shown
        // No larger in memory than it is drawn. Height only: the width follows from the shape
        sourceSize.width: root.icon ? Math.ceil(root.width * Screen.devicePixelRatio) : 0
        sourceSize.height: Math.ceil(root.height * Screen.devicePixelRatio)
        fillMode: root.fill ? Image.PreserveAspectCrop : Image.PreserveAspectFit
        opacity: status === Image.Ready ? 1 : 0

        Behavior on opacity {
            NumberAnimation {
                duration: root.fadeTime
            }
        }
    }

    Image {
        id: other

        anchors.centerIn: parent
        width: Math.min(128, parent.height * 0.6)
        height: width
        asynchronous: !String(source).startsWith("image:")    // theme icons are not safe in the thread of the pictures
        source: shot.none ? root.instead : ""
        sourceSize: Qt.size(width * Screen.devicePixelRatio, width * Screen.devicePixelRatio)
    }
}
