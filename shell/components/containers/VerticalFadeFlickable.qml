import QtQuick
import qs.components.effects

StyledFlickable {
    id: root

    flickableDirection: Flickable.VerticalFlick

    layer.enabled: true
    layer.effect: VerticalFade {
        view: root
    }
}
