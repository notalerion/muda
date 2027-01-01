import QtQuick
import qs.components.effects

StyledFlickable {
    id: root

    flickableDirection: Flickable.VerticalFlick

    clip: !layer.enabled
    layer.enabled: !(atYBeginning && atYEnd)
    layer.effect: VerticalFade {
        view: root
    }
}
