import QtQuick
import Quickshell

ShellRoot {
    FloatingWindow {
        id: window

        title: "Install Muda"
        implicitWidth: 1920
        implicitHeight: 1080
        color: "black"
        onVisibleChanged: if (!visible) Qt.quit()

        // Asked for while it opens, the place that Muda gives to new windows wins, and the terminal, which is full screen
        // too, takes it away. So it is asked for until it is there, only while the window is in use
        Timer {
            interval: 400
            repeat: true
            running: page.Window.active && window.height < (window.screen?.height ?? 0)
            onTriggered: {
                window.fullscreen = false;
                window.fullscreen = true;
            }
        }
        Loader {
            id: page

            anchors.fill: parent
            focus: true
            source: "file:///usr/lib/muda/current/os/installer/Live.qml"
        }
    }
}
