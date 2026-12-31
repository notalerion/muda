import QtQuick
import Quickshell
import Quickshell.Wayland
import Caelestia.Config
import qs.components.containers
import qs.components.effects
import qs.services

StyledWindow {
    id: root

    required property ShellScreen modelData
    required property bool open
    default property alias content: surface.data

    anchors.left: true
    anchors.right: true
    anchors.top: true
    anchors.bottom: true

    screen: modelData
    animType: StyledWindow.NoAnim
    WlrLayershell.exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: root.open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    mask: root.open ? null : empty

    Region {
        id: empty
    }

    FocusScope {
        id: surface

        anchors.fill: parent
        focus: true
    }

    InvertedCorners {
        anchors.fill: parent
        radius: Config.border.screenRounding * (ShellState.componentsFor(root.modelData)?.rootWindow?.roundingScale ?? 0)
    }
}
