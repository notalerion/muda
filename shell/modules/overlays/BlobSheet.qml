import QtQuick
import QtQuick.Effects
import Caelestia.Blobs
import Caelestia.Config
import Caelestia.Scheme
import qs.components

Item {
    id: root

    readonly property alias group: group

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
        group: group
        anchors.fill: parent
    }
}
