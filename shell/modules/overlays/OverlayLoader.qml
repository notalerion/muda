import QtQuick
import qs.components

OpenedPart {
    id: root

    property bool open
    property real contentOpacity: open ? 1 : 0

    signal cancelled
    signal gone

    asked: root.contentOpacity > 0
    given: ({ overlay: root })
    onCancelled: open = false
    onContentOpacityChanged: {
        if (!open && contentOpacity === 0)
            gone();
    }

    Behavior on contentOpacity {
        Anim {
            type: Anim.SlowEffects
        }
    }
}
