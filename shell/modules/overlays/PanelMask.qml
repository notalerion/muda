import QtQuick
import Caelestia.Config
import qs.modules.drawers

// Where Caelestia's own bar and panels are, for RegionClients
PanelBlobs {
    required property var shellComponents

    panels: shellComponents.panels
    bar: shellComponents.bar
    color: "white"
    smoothing: Config.border.smoothing
    deformScale: 0
    borderThickness: shellComponents.rootWindow.borderThickness
    borderRounding: Config.border.rounding * shellComponents.rootWindow.roundingScale
    sdfBorderOffset: shellComponents.rootWindow.sdfBorderOffset
}
