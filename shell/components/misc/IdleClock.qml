// New: looked at IdleMonitor itself and hypridle, whose times are read once at its start
import QtQuick
import Quickshell.Wayland

// https://github.com/quickshell-mirror/quickshell/blob/master/src/wayland/idle_notify/monitor.cpp: an IdleMonitor that gets another timeout while enabled is deaf
IdleMonitor {
    id: root

    required property real wait
    property bool wanted: true
    property bool ready: false

    function begin(): void {
        root.timeout = root.wait;
        root.ready = true;
    }

    function renew(): void {
        if (!root.ready || root.isIdle || root.timeout === root.wait)
            return;
        root.ready = false;
        Qt.callLater(root.begin);
    }

    enabled: root.wanted && root.ready && root.timeout > 0
    onWaitChanged: Qt.callLater(root.renew)
    onIsIdleChanged: Qt.callLater(root.renew)
    Component.onCompleted: root.begin()
}
