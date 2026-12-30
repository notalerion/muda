// SPDX-License-Identifier: GPL-3.0-only
// Adapted from end-4/dots-hyprland (GPL-3.0)
import QtQuick
import Quickshell

Image {
    id: root

    property list<string> fallbacks: []
    property int currentFallbackIndex: 0

    asynchronous: true
    retainWhileLoading: true
    visible: opacity > 0
    opacity: status === Image.Ready ? 1 : 0

    Behavior on opacity {
        NumberAnimation {
            duration: 120
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Looks.transition.easing.bezierCurve.easeIn
        }
    }

    onStatusChanged: {
        if (root.status === Image.Error && root.currentFallbackIndex < root.fallbacks.length) {
            const idx = root.currentFallbackIndex;
            root.currentFallbackIndex = idx + 1;
            root.source = root.fallbacks[idx];
        }
    }

    sourceSize: {
        // qmllint disable missing-property
        const dpr = root.QsWindow.window?.devicePixelRatio ?? 1;
        // qmllint enable missing-property
        return Qt.size(Math.max(1, Math.round(root.width * dpr)), Math.max(1, Math.round(root.height * dpr)));
    }
}
