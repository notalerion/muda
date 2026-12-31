// SPDX-License-Identifier: GPL-3.0-or-later
// The icons of SignIn.qml without the shell; prototype/profiles/slots/lock/windows/Icon.qml draws them in the lock
import QtQuick
import QtQuick.Effects

Item {
    id: root

    property string sign: ""
    property int size: 20
    property color ink: "#FFFFFF"

    implicitWidth: root.size
    implicitHeight: root.size

    Image {
        id: picture

        anchors.fill: parent
        anchors.margins: -Math.round(root.size / 8)
        visible: false
        source: root.sign !== "" ? Qt.resolvedUrl(`icons/${root.sign}.svg`) : ""
        sourceSize: Qt.size(Math.round(width * Screen.devicePixelRatio), Math.round(height * Screen.devicePixelRatio))
    }
    MultiEffect {
        anchors.fill: picture
        source: picture
        brightness: 1
        colorization: 1
        colorizationColor: root.ink
    }
}
