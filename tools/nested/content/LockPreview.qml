import QtQuick
import Quickshell
import Quickshell.Wayland

// Shows a lock part in a plain window on every output. Nothing is locked. See `look`.
Variants {
    id: root

    required property var services
    required property var bus
    property var part: null
    property var tokens: ({})

    model: part ? Quickshell.screens : []

    PanelWindow {
        id: window

        required property var modelData

        screen: modelData
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "test-lock-preview"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand
        exclusionMode: ExclusionMode.Ignore
        color: "black"
        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }

        Component.onCompleted: {
            const item = root.part.createObject(contentItem, {
                screen: modelData,
                tokens: root.tokens,
                services: root.services,
                bus: root.bus,
                committed: true
            });
            item.anchors.fill = contentItem;
        }
    }
}
