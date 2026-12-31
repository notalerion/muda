import QtQuick
import Quickshell
import qs.components

LazyLoader {
    id: root

    property bool open
    property real contentOpacity: open ? 1 : 0

    signal cancelled
    signal gone

    onCancelled: open = false
    onContentOpacityChanged: {
        if (!open && contentOpacity === 0)
            gone();
    }

    activeAsync: contentOpacity > 0

    Behavior on contentOpacity {
        Anim {
            type: Anim.SlowEffects
        }
    }
}
