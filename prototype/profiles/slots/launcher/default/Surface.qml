pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import "../../../styles/default"

// qmllint disable uncreatable-type
PanelWindow {
    // qmllint enable uncreatable-type
    id: root

    required property var tokens
    required property var services
    required property var bus
    property bool committed: false

    property bool open: false
    readonly property bool surfaceReady: true
    readonly property bool mustMap: false
    readonly property string surfaceNamespace: WlrLayershell.namespace
    readonly property int reportedExclusiveZone: 0

    readonly property color bgColor: root.tokens?.bg ?? "#181926"
    readonly property color surfaceColor: root.tokens?.surface ?? "#24273a"
    readonly property color fgColor: root.tokens?.fg ?? "#cad3f5"
    readonly property color mutedColor: root.tokens?.muted ?? "#6e738d"
    readonly property color accentColor: root.tokens?.accent ?? "#8aadf4"
    readonly property color borderColor: root.tokens?.border ?? "#363a4f"
    readonly property int cardWidth: Number(root.tokens?.width ?? 420)
    readonly property int cardHeight: Number(root.tokens?.height ?? 320)
    readonly property int cornerRadius: Number(root.tokens?.radius ?? 14)
    readonly property int edgeOffset: Number(root.tokens?.offset ?? 56)

    visible: root.committed && root.open
    color: "transparent"

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    WlrLayershell.namespace: "muda-proto-launcher-default"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.exclusionMode: ExclusionMode.Ignore
    WlrLayershell.keyboardFocus: root.visible ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    Connections {
        target: root.bus

        function onSlotOpenChanged(slot: string, screenName: string, isOpen: bool): void {
            const myScreen = root.screen ? root.screen.name : "";
            if (slot === "launcher" && (screenName === "" || screenName === myScreen))
                root.open = isOpen;
        }
    }

    Item {
        anchors.fill: parent
        focus: root.visible
        Keys.onEscapePressed: root.bus.close("launcher", root.screen ? root.screen.name : "")

        MouseArea {
            anchors.fill: parent
            onClicked: root.bus.close("launcher", root.screen ? root.screen.name : "")
        }

        CardFrame {
            x: Math.min(root.edgeOffset, Math.max(12, root.width - width - 12))
            y: Math.max(16, Math.floor((root.height - height) / 2))
            width: Math.max(200, Math.min(root.cardWidth, root.width - 32))
            height: Math.max(180, Math.min(root.cardHeight, root.height - 64))
            bgColor: root.bgColor
            borderColor: root.borderColor
            cornerRadius: root.cornerRadius

            MouseArea {
                anchors.fill: parent
            }

            Column {
                anchors {
                    fill: parent
                    margins: 16
                }
                spacing: 10

                Text {
                    text: `Launcher · ${root.services.profile.name}`
                    color: root.fgColor
                    font {
                        pixelSize: 15
                        bold: true
                    }
                }

                Rectangle {
                    width: parent.width
                    height: 34
                    radius: Math.max(6, root.cornerRadius - 4)
                    color: root.surfaceColor
                    border {
                        width: 1
                        color: root.accentColor
                    }

                    Text {
                        anchors {
                            left: parent.left
                            leftMargin: 12
                            verticalCenter: parent.verticalCenter
                        }
                        text: root.services.i18n.tr("Search applications...")
                        color: root.mutedColor
                        font.pixelSize: 12
                    }
                }

                Repeater {
                    model: root.services.apps.entries.slice(0, 4)

                    Rectangle {
                        id: appRow

                        required property var modelData
                        required property int index

                        width: parent.width
                        height: 36
                        radius: 8
                        color: appRow.index === 0 ? root.surfaceColor : "transparent"

                        Text {
                            anchors {
                                left: parent.left
                                leftMargin: 12
                                verticalCenter: parent.verticalCenter
                            }
                            text: appRow.modelData.name
                            color: appRow.index === 0 ? root.accentColor : root.fgColor
                            font.pixelSize: 13
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                root.services.apps.launch(appRow.modelData.id);
                                root.bus.close("launcher", root.screen ? root.screen.name : "");
                            }
                        }
                    }
                }
            }
        }
    }
}
