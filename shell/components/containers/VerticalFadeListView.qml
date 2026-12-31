import QtQuick
import qs.components.effects

StyledListView {
    id: root

    orientation: ListView.Vertical
    flickableDirection: Flickable.VerticalFlick

    layer.enabled: true
    layer.effect: VerticalFade {
        view: root
    }
}
