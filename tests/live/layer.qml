// A see-through panel with the name of our bar, to see the blur of the layer rule
import QtQuick
import Quickshell
import Quickshell.Wayland

PanelWindow {
    WlrLayershell.namespace: "muda-bar"
    exclusionMode: ExclusionMode.Ignore
    anchors.top: true
    anchors.left: true
    margins.top: 150
    margins.left: 0
    implicitWidth: 500
    implicitHeight: 200
    color: "#a0204060"
}
