import QtQuick
import Quickshell

ShellRoot {
    FloatingWindow {
        title: "Install Muda"
        implicitWidth: 1920
        implicitHeight: 1080
        fullscreen: true
        color: "black"
        onVisibleChanged: if (!visible) Qt.quit()

        Loader {
            id: installer

            anchors.fill: parent
            focus: true
            source: "file:///usr/lib/muda/current/os/installer/ui/Main.qml"
        }
        Connections {
            target: installer.item

            function onTerminal(): void {
                Quickshell.execDetached(["muda-live-terminal"]);
            }
            function onGparted(): void {
                Quickshell.execDetached(["sudo", "-E", "gparted"]);
            }
            function onLeave(): void {
                Qt.quit();
            }
            function onRestart(): void {
                Quickshell.execDetached(["systemctl", "reboot"]);
            }
        }
    }
}
