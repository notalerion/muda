// SPDX-License-Identifier: GPL-3.0-or-later
// Writing of a free widget: the same letters and colours in every style. face: "wide", "thin", "tall", "tech", "gold", "paint", "marker" or "pixel".
// tone: "white", "black", "rose", "sky", "gold", "lime" or a colour
import QtQuick

Text {
    id: root

    property string face: "wide"
    property string tone: "white"
    property bool strong: true
    property int px: 24
    property real spread: root.face === "wide" ? root.px * 0.18 : 0 // between letters; not font.letterSpacing, which would drop the face

    FontLoader {
        id: file

        source: Qt.resolvedUrl("fonts/" + (({ wide: root.strong ? "Syncopate-Bold" : "Syncopate-Regular", thin: "Italiana-Regular", tall: "BebasNeue-Regular", pixel: "Monocraft", gold: "Cinzel-SemiBold", paint: "RubikWetPaint-Regular", marker: "PermanentMarker-Regular", tech: root.strong ? "Rajdhani-Bold" : "Rajdhani-SemiBold" })[root.face] ?? "Syncopate-Bold") + ".ttf")
    }

    textFormat: Text.PlainText
    renderType: Text.CurveRendering
    elide: Text.ElideRight
    color: ({ white: "#ffffff", black: "#101010", rose: "#ff5c8a", sky: "#7fd3ff", gold: "#ffcf5c", lime: "#a6f28f" })[root.tone] ?? root.tone
    font: ({ family: file.font.family, weight: file.font.weight, pixelSize: root.px, letterSpacing: root.spread })
}
