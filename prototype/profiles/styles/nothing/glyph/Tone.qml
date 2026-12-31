// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at Dm.qml (dots, takes light away) and modules/icons/filter.py (Python, one file for each picture)
// Any picture in the ink of the theme, its strongest part at full ink: layer.enabled: true; layer.effect: Tone {}
import QtQuick

ShaderEffect {
    property real paper: Theme.light ? 1 : 0
    property color ink: Theme.fg
    vertexShader: Qt.resolvedUrl("shaders/tone.vert.qsb")
    fragmentShader: Qt.resolvedUrl("shaders/tone.frag.qsb")
}
