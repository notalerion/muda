import QtQuick
import qs.components.effects

StyledListView {
    id: root

    orientation: ListView.Vertical
    flickableDirection: Flickable.VerticalFlick

    clip: !layer.enabled
    layer.enabled: !(atYBeginning && atYEnd)
    layer.effect: VerticalFade {
        view: root
    }
}
