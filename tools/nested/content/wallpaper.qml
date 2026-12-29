import QtQuick
import Quickshell
import Quickshell.Wayland

ShellRoot {
    Variants {
        model: Quickshell.screens

        PanelWindow {
            required property var modelData

            screen: modelData
            WlrLayershell.layer: WlrLayer.Background
            WlrLayershell.namespace: "test-wallpaper"
            exclusionMode: ExclusionMode.Ignore
            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }

            Image {
                anchors.fill: parent
                source: "file://" + (parent.height > parent.width && Quickshell.env("TEST_WALLPAPER_PORTRAIT") || Quickshell.env("TEST_WALLPAPER"))
                fillMode: Image.PreserveAspectCrop
                sourceSize.height: 1920
            }
        }
    }
}
