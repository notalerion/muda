// From: widgets/notifs/NotifItem.qml and modules/bar/popouts/Wrapper.qml, where each had its own
import QtQuick

Loader {
    id: root

    required property bool shouldBeActive
    property int inType: Anim.DefaultEffects
    property int outType: Anim.DefaultEffects
    property bool made: false

    active: shouldBeActive || opacity > 0
    opacity: made && shouldBeActive ? 1 : 0
    Component.onCompleted: made = true

    Behavior on opacity {
        id: fading

        Anim {
            type: fading.targetValue > 0 ? root.inType : root.outType
        }
    }
}
