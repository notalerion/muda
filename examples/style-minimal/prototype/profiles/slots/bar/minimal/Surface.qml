// From: prototype/profiles/new-part.sh bar minimal, then filled in
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import "../../../styles/minimal"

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
    readonly property int thickness: root.tokens.thickness ?? 40
    readonly property int reportedExclusiveZone: root.committed ? root.thickness : 0
    readonly property string screenName: root.screen ? root.screen.name : ""

    visible: root.committed
    color: root.tokens.bg
    implicitHeight: root.thickness
    anchors { top: true; left: true; right: true }

    WlrLayershell.namespace: "muda-proto-bar-minimal"
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.exclusiveZone: root.reportedExclusiveZone

    Row {
        anchors { left: parent.left; leftMargin: 8; verticalCenter: parent.verticalCenter }
        spacing: 4

        Key {
            tokens: root.tokens
            text: root.services.i18n.tr("Apps")
            onPressed: root.bus.toggle("launcher", root.screenName)
        }

        Repeater {
            model: root.services.wm.desktopsFor(root.screenName)

            Key {
                required property var modelData

                tokens: root.tokens
                text: modelData.name || modelData.number
                chosen: modelData.id === root.services.wm.activeWorkspaceFor(root.screenName)
                onPressed: root.services.wm.focusWorkspace(modelData.id, root.screenName)
            }
        }
    }

    Key {
        anchors.centerIn: parent
        tokens: root.tokens
        text: root.services.clock.timeText
        onPressed: root.bus.toggle("notifications", root.screenName)
    }

    Row {
        anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
        spacing: 4

        Key {
            tokens: root.tokens
            text: `${root.services.i18n.tr("Volume")} ${Math.round(root.services.audio.volume * 100)} %`
            onPressed: root.bus.toggle("quickSettings", root.screenName)
        }

        Key {
            visible: root.services.power.hasBattery
            tokens: root.tokens
            text: `${root.services.i18n.tr("Battery")} ${root.services.power.batteryPercent} %`
            onPressed: root.bus.toggle("quickSettings", root.screenName)
        }

        Key {
            tokens: root.tokens
            text: root.services.i18n.tr("Power")
            onPressed: root.bus.toggle("power", root.screenName)
        }
    }
}
