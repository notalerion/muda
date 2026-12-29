pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import "../../../styles/default"

// Third slot ("power") added as new files only, without touching ProfileManager.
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
    readonly property color accentColor: root.tokens?.accent ?? "#8aadf4"
    readonly property color borderColor: root.tokens?.border ?? "#363a4f"

    function tr(text: string): string {
        return root.services?.i18n ? root.services.i18n.tr(text) : text;
    }

    visible: root.committed && root.open
    color: "transparent"

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    WlrLayershell.namespace: "muda-proto-power-default"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.exclusionMode: ExclusionMode.Ignore
    WlrLayershell.keyboardFocus: root.visible ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    Connections {
        target: root.bus

        function onSlotOpenChanged(slot: string, screenName: string, isOpen: bool): void {
            const myScreen = root.screen ? root.screen.name : "";
            if (slot === "power" && (screenName === "" || screenName === myScreen))
                root.open = isOpen;
        }
    }

    Item {
        anchors.fill: parent
        focus: root.visible
        Keys.onEscapePressed: root.bus.close("power", root.screen ? root.screen.name : "")

        MouseArea {
            anchors.fill: parent
            onClicked: root.bus.close("power", root.screen ? root.screen.name : "")
        }

        CardFrame {
            anchors.centerIn: parent
            width: Math.min(300, root.width - 32)
            height: 150
            bgColor: root.bgColor
            borderColor: root.borderColor
            cornerRadius: Number(root.tokens?.radius ?? 12)

            MouseArea {
                anchors.fill: parent
            }

            Column {
                anchors {
                    fill: parent
                    margins: 16
                }
                spacing: 12

                Text {
                    text: `${root.tr("Power")} · ${root.services.profile.name}`
                    color: root.fgColor
                    font {
                        pixelSize: 14
                        bold: true
                    }
                }

                Row {
                    spacing: 8

                    Repeater {
                        model: [
                            { label: root.tr("Lock"), action: "lock" },
                            ...(root.services?.session?.canSuspend === false ? [] : [{ label: root.tr("Sleep"), action: "suspend" }]),
                            { label: root.tr("Reboot"), action: "reboot" },
                            { label: root.tr("Off"), action: "poweroff" }
                        ]

                        Rectangle {
                            id: actionBtn

                            required property var modelData

                            width: 60
                            height: 36
                            radius: 6
                            color: btnMouse.containsMouse ? root.accentColor : root.surfaceColor
                            border {
                                width: 1
                                color: root.borderColor
                            }

                            Text {
                                anchors.centerIn: parent
                                text: actionBtn.modelData.label
                                color: btnMouse.containsMouse ? root.bgColor : root.fgColor
                                font.pixelSize: 11
                            }

                            MouseArea {
                                id: btnMouse

                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    const fn = root.services.session[actionBtn.modelData.action];
                                    if (fn)
                                        fn();
                                    root.bus.close("power", root.screen ? root.screen.name : "");
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
