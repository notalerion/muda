// SPDX-License-Identifier: GPL-3.0-or-later
// A flat picture. Names are those of Material Symbols (fonts.google.com/icons); windows and nothing have their own drawing
// of the usual ones in kit/fluent and kit/dots, and the letter of that font for the rest
import QtQuick
import QtQuick.Effects

Item {
    id: root

    property string name: ""
    property int size: 16
    property color color: Kit.look.fg
    readonly property bool drawn: (Kit.look.drawn[Kit.look.iconSet] ?? []).includes(root.name)

    implicitWidth: root.size
    implicitHeight: root.size

    Image {
        id: picture

        anchors.fill: parent
        visible: false
        source: root.drawn ? Qt.resolvedUrl(`${Kit.look.iconSet}/${root.name}.svg`) : ""
        sourceSize: Qt.size(root.size * 2, root.size * 2)
    }

    MultiEffect {
        anchors.fill: picture
        visible: root.drawn && picture.status === Image.Ready
        source: visible ? picture : null
        brightness: 1
        colorization: 1
        colorizationColor: root.color
    }

    Text {
        anchors.centerIn: parent
        visible: !root.drawn
        text: root.name
        color: root.color
        font.family: "Material Symbols Rounded"
        font.pixelSize: root.size + 2
    }
}
