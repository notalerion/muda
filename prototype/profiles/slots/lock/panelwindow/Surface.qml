import QtQuick
import Quickshell
import Quickshell.Wayland

// Deliberate wrong-type lock part (PanelWindow instead of Item) for testing StubLockHost fallback.
// qmllint disable uncreatable-type
PanelWindow {
    // qmllint enable uncreatable-type
    id: root

    required property var tokens
    required property var services
    required property var bus
    property bool committed: false

    readonly property bool surfaceReady: true
    readonly property bool mustMap: false

    visible: false
    color: "transparent"
    WlrLayershell.namespace: "muda-proto-lock-panelwindow"
    WlrLayershell.exclusionMode: ExclusionMode.Ignore
}
