// SPDX-License-Identifier: GPL-3.0-or-later
// New: the nine shaders of the painted widgets, which each said this by itself
import QtQuick

ShaderEffect {
    id: root

    required property var w
    readonly property real dots: root.w.pixelScale || 1

    layer.enabled: root.visible && root.width > 0 && root.height > 0
    layer.smooth: true
    layer.textureSize: Qt.size(Math.max(1, Math.ceil(root.width * root.dots)), Math.max(1, Math.ceil(root.height * root.dots)))
}
