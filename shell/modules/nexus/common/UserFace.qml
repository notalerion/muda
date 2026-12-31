// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import Caelestia.Config
import Caelestia.Scheme
import qs.components

// The round picture of an account, or a head
ClipRect {
    id: root

    property string source
    property int size: 96
    property color ink: Colours.palette.onSecondaryContainer

    implicitWidth: root.size
    implicitHeight: root.size
    radius: root.size / 2
    color: Colours.palette.secondaryContainer

    MaterialIcon {
        anchors.centerIn: parent
        visible: picture.status !== Image.Ready
        text: "person"
        fill: 1
        color: root.ink
        fontStyle: root.size > 60 ? Tokens.font.icon.extraLarge : Tokens.font.icon.medium
    }

    Image {
        id: picture

        anchors.fill: parent
        asynchronous: true
        source: root.source
        sourceSize: Qt.size(root.size * 2, root.size * 2)
        fillMode: Image.PreserveAspectCrop
    }
}
