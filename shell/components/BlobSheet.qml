import QtQuick
import QtQuick.Effects
import Caelestia.Blobs
import Caelestia.Config
import Caelestia.Scheme

Item {
    id: root

    readonly property alias group: group
    readonly property alias edge: edge
    property alias color: group.color
    property alias smoothing: group.smoothing

    layer.enabled: true
    layer.effect: MultiEffect {
        shadowEnabled: true
        blurMax: 15
        shadowColor: Qt.alpha("black", 0.4)
    }

    BlobGroup {
        id: group

        smoothing: root.Tokens.rounding.extraLargeIncreased
        color: Colours.palette.secondaryContainer

        Behavior on color {
            CAnim {}
        }
    }

    BlobInvertedRect {
        id: edge

        group: group
        anchors.fill: parent
    }
}
