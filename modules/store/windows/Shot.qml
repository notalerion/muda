// SPDX-License-Identifier: GPL-3.0-or-later
// A picture of a program out of the cache of the engine; asked for when it is first drawn.
// Without one: the icon, large and out of focus, in its own colours
import QtQuick
import QtQuick.Effects
import Quickshell.Widgets

ClippingRectangle {
    id: root

    property var ui: null
    property string app: ""
    property int index: 0
    property string size: "small"
    property bool fill: true                // cut to fill the place
    property bool backdrop: true            // the colours of the icon while there is no picture
    readonly property string url: ui.model.pictures[ui.model.pictureName(app, index, size)] ?? ""
    readonly property bool there: picture.status === Image.Ready
    readonly property bool none: url === "none" || picture.status === Image.Error
    readonly property real shape: there ? picture.implicitWidth / Math.max(1, picture.implicitHeight) : 0

    function load(): void {
        if (root.app && root.index >= 0)
            root.ui.model.loadPicture(root.app, root.index, root.size);
    }

    Component.onCompleted: load()
    onAppChanged: load()
    color: root.ui.dark ? "#2a2d33" : "#dfe5ee"

    Loader {
        anchors.fill: parent
        active: root.backdrop && !root.there

        sourceComponent: Item {
            Image {
                id: icon

                width: 64
                height: 64
                visible: false
                sourceSize: Qt.size(64, 64)
                source: root.ui.model.appById[root.app]?.icon ?? ""
            }

            MultiEffect {
                // Blurred small and then made large: soft, and cheap
                anchors.centerIn: parent
                width: 96
                height: 96
                scale: Math.max(parent.width, parent.height) * 1.5 / width
                source: icon
                autoPaddingEnabled: false
                blurEnabled: true
                blur: 1
                blurMax: 32
                saturation: 0.25
                opacity: 0.9
            }
        }
    }

    Image {
        id: picture

        anchors.fill: parent
        asynchronous: true
        opacity: root.there ? 1 : 0
        source: root.url && root.url !== "none" ? root.url : ""
        sourceSize.height: Math.ceil(root.height * Screen.devicePixelRatio)
        fillMode: root.fill ? Image.PreserveAspectCrop : Image.PreserveAspectFit

        Behavior on opacity {
            NumberAnimation {
                duration: 167
            }
        }
    }
}
