// SPDX-License-Identifier: GPL-3.0-or-later
// From: shell.qml of services and of store, which each drew it once
pragma ComponentBehavior: Bound

import QtQuick

Frame {
    id: root

    required property var model
    required property var faceOf
    property size room: Qt.size(1080, 720)
    readonly property alias wears: look

    fullscreen: face.item?.whole ?? false
    base: look.base
    implicitWidth: Math.min(room.width, (screen?.width ?? 1920) - 80)
    implicitHeight: Math.min(room.height, (screen?.height ?? 1080) - 120)
    minimumSize: Qt.size(420, 360)

    Look {
        id: look

        frame: root
        onFaceChanged: face.show()
    }

    Loader {
        id: face

        function show(): void {
            face.setSource(root.faceOf(look.face), { model: root.model, look: look });
        }

        anchors.fill: parent
        focus: true
        Component.onCompleted: show()
        onLoaded: (item as Item).forceActiveFocus()
    }

    WayBack {
        can: root.model.mayGoBack ?? false
        onBack: root.model.back()
    }
}
