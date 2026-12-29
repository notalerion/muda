import QtQuick
import Quickshell
import Quickshell.Wayland

// Deliberate never-mapping bar surface for testing the 2 s watchdog rollback.
// qmllint disable uncreatable-type
PanelWindow {
    // qmllint enable uncreatable-type
    id: root

    required property var tokens
    required property var services
    required property var bus
    property bool committed: false

    readonly property bool surfaceReady: true
    readonly property bool mustMap: true
    readonly property string surfaceNamespace: WlrLayershell.namespace
    readonly property int reportedExclusiveZone: 0

    visible: false
    color: "transparent"
    implicitHeight: 28

    anchors {
        top: true
        left: true
        right: true
    }

    WlrLayershell.namespace: "muda-proto-bar-stalled"
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.exclusionMode: ExclusionMode.Ignore
}
