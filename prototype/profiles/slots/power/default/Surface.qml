pragma ComponentBehavior: Bound

import QtQuick
import qs.pieces
import "../../../styles/default"

PanelSurface {
    id: root

    readonly property color bgColor: root.tokens?.bg ?? "#181926"
    readonly property color surfaceColor: root.tokens?.surface ?? "#24273a"
    readonly property color fgColor: root.tokens?.fg ?? "#cad3f5"
    readonly property color accentColor: root.tokens?.accent ?? "#8aadf4"
    readonly property color borderColor: root.tokens?.border ?? "#363a4f"

    slot: "power"
    style: "default"
    overBar: true

    view: PanelView {
        id: picture

        motion: way

        AtOnce {
            id: way
        }

        CardFrame {
            anchors.centerIn: parent
            width: Math.min(300, picture.width - 32)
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
                                    root.dismiss();
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
