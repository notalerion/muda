// SPDX-License-Identifier: GPL-3.0-or-later
// From: prototype/profiles/slots/taskView, where each style had its own
// Something is carried with the pointer and let go: `dropped` says where in the window. The style moves the picture.
import QtQuick

DragHandler {
    id: root

    property point last

    signal dropped(at: point)

    target: null
    onCentroidChanged: {
        if (root.active)
            root.last = root.centroid.scenePosition;
    }
    onActiveChanged: {
        if (!root.active)
            root.dropped(root.last);
    }
}
