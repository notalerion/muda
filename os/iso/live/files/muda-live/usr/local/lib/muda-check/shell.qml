import QtQuick
import Quickshell

ShellRoot {
    FloatingWindow {
        title: "Check this computer"
        implicitWidth: 980
        implicitHeight: 720
        color: "#1c1c1d"
        onVisibleChanged: if (!visible) Qt.quit()

        Loader {
            anchors.fill: parent
            focus: true
            source: "file:///usr/lib/muda/current/os/installer/LiveCheck.qml"
        }
    }
}
