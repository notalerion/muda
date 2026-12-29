import QtQuick
import Quickshell

// Lock content part only: the engine always owns WlSessionLock and PAM.
Item {
    id: root

    property ShellScreen screen: null
    required property var tokens
    required property var services
    required property var bus
    property bool committed: false

    readonly property bool surfaceReady: true
    readonly property bool mustMap: false

    Column {
        anchors.centerIn: parent
        spacing: 10

        Text {
            text: root.services.clock.timeText
            color: root.tokens?.fg ?? "#cad3f5"
            font.pixelSize: 28
        }

        Text {
            text: root.services.session.busy
                ? root.services.i18n.tr("Checking...")
                : (root.services.session.error || root.services.i18n.tr("Locked"))
            color: root.tokens?.muted ?? "#6e738d"
            font.pixelSize: 12
        }
    }
}
