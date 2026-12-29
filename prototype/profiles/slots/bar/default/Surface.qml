pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland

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
    readonly property int thickness: Number(root.tokens?.thickness ?? 44)
    readonly property int reportedExclusiveZone: root.committed ? root.thickness : 0

    readonly property color bgColor: root.tokens?.bg ?? "#181926"
    readonly property color surfaceColor: root.tokens?.surface ?? "#24273a"
    readonly property color fgColor: root.tokens?.fg ?? "#cad3f5"
    readonly property color mutedColor: root.tokens?.muted ?? "#6e738d"
    readonly property color accentColor: root.tokens?.accent ?? "#8aadf4"
    readonly property color borderColor: root.tokens?.border ?? "#363a4f"
    readonly property int cornerRadius: Number(root.tokens?.radius ?? 10)

    visible: root.committed
    color: "transparent"
    implicitWidth: root.thickness

    anchors {
        left: true
        top: true
        bottom: true
    }

    WlrLayershell.namespace: "muda-proto-bar-default"
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.exclusionMode: ExclusionMode.Normal
    WlrLayershell.exclusiveZone: root.committed ? root.thickness : 0

    Rectangle {
        anchors.fill: parent
        color: root.bgColor

        Rectangle {
            anchors {
                top: parent.top
                bottom: parent.bottom
                right: parent.right
            }
            width: 1
            color: root.borderColor
        }

        // Top launcher trigger (communicates only via bus)
        Rectangle {
            id: launcherBtn

            anchors {
                top: parent.top
                topMargin: 10
                horizontalCenter: parent.horizontalCenter
            }
            width: Math.max(24, root.thickness - 14)
            height: width
            radius: Math.min(root.cornerRadius, width / 2)
            color: launcherMouse.containsMouse ? root.accentColor : root.surfaceColor
            border {
                width: 1
                color: root.borderColor
            }

            Rectangle {
                anchors.centerIn: parent
                width: 10
                height: 10
                radius: 5
                color: launcherMouse.containsMouse ? root.bgColor : root.accentColor
            }

            MouseArea {
                id: launcherMouse

                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.bus.toggle("launcher", root.screen ? root.screen.name : "")
            }
        }

        // Center workspace pills
        Column {
            anchors.centerIn: parent
            spacing: 8

            Repeater {
                model: root.services.wm.desktopsFor(root.screen?.name ?? "").map(d => d.id)

                Rectangle {
                    id: wsPill

                    required property int modelData

                    readonly property bool active: wsPill.modelData === root.services.wm.activeWorkspaceFor(root.screen?.name ?? "")

                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 6
                    height: wsPill.active ? 22 : 6
                    radius: 3
                    color: wsPill.active ? root.accentColor : root.mutedColor

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.services.wm.focusWorkspace(wsPill.modelData, root.screen?.name ?? "")
                    }
                }
            }
        }

        // Bottom clock + power trigger
        Column {
            anchors {
                bottom: parent.bottom
                bottomMargin: 10
                horizontalCenter: parent.horizontalCenter
            }
            spacing: 6

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: root.services.clock.stackedTimeText
                horizontalAlignment: Text.AlignHCenter
                color: root.fgColor
                font {
                    pixelSize: 11
                    bold: true
                }
            }

            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                width: 24
                height: 24
                radius: 12
                color: powerMouse.containsMouse ? root.accentColor : root.surfaceColor
                border {
                    width: 1
                    color: root.borderColor
                }

                Text {
                    anchors.centerIn: parent
                    text: "P"
                    color: powerMouse.containsMouse ? root.bgColor : root.mutedColor
                    font.pixelSize: 10
                }

                MouseArea {
                    id: powerMouse

                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.bus.toggle("power", root.screen ? root.screen.name : "")
                }
            }
        }
    }
}
