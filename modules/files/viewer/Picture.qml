// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick

Image {
    id: root

    property var look: null
    property var skin: ({})
    property var shown: ({})
    property size room
    readonly property size natural: Qt.size(implicitWidth / Screen.devicePixelRatio, implicitHeight / Screen.devicePixelRatio)

    signal failed

    sourceSize: Qt.size(room.width * Screen.devicePixelRatio, room.height * Screen.devicePixelRatio)
    fillMode: Image.PreserveAspectFit
    autoTransform: true
    asynchronous: true
    retainWhileLoading: true
    cache: false
    onStatusChanged: if (status === Image.Error) root.failed()
}
