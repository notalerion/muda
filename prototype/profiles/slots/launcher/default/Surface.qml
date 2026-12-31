pragma ComponentBehavior: Bound

import QtQuick
import qs.pieces
import "../../../styles/default"

PanelSurface {
    id: root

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

    slot: "launcher"
    style: "default"
    overBar: true
    fresh: true

    view: PanelView {
        motion: way

        AtOnce {
            id: way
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
                                root.dismiss();
                            }
                        }
                    }
                }
            }
        }
    }
}
