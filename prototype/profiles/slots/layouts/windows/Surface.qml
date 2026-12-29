// SPDX-License-Identifier: GPL-3.0-or-later
// Win + Space and the ENG mark of the taskbar: the keyboard layouts, 360 px above the clock, rows of 60.
// It goes by itself when the pointer is not on it.
pragma ComponentBehavior: Bound

import QtQuick
import "../../../styles/windows"

WKeyPanel {
    id: root

    readonly property var board: root.services.layouts

    slot: "layouts"
    side: "right"
    passive: true
    onOpenChanged: {
        if (root.open)
            root.board.load();
    }

    Timer {
        id: goAway

        running: root.open && !over.hovered
        interval: 1800
        onTriggered: root.dismiss()
    }

    Connections {
        target: root.board

        function onCurrentChanged(): void {
            if (root.open)
                goAway.restart();
        }
    }

    HoverHandler {
        id: over
    }

    card: Rectangle {
        implicitWidth: 360
        implicitHeight: rows.height + 49
        width: implicitWidth
        height: implicitHeight
        color: Looks.colors.bgPanelBody

        Column {
            id: rows

            width: parent.width
            topPadding: 4
            bottomPadding: 4

            Repeater {
                model: root.board.list

                Item {
                    id: row

                    required property var modelData
                    required property int index
                    readonly property bool current: root.board.current === row.index

                    width: rows.width
                    height: 60

                    Rectangle {
                        anchors.fill: parent
                        anchors.margins: 2
                        anchors.leftMargin: 4
                        anchors.rightMargin: 4
                        radius: Looks.radius.medium
                        color: area.pressed ? Looks.colors.bg2Active : row.current || area.containsMouse ? Looks.colors.bg2Hover : "transparent"

                        Rectangle {
                            visible: row.current
                            anchors.verticalCenter: parent.verticalCenter
                            width: 3
                            height: 16
                            radius: 1.5
                            color: Looks.colors.accent
                        }
                    }

                    WText {
                        x: 20
                        anchors.verticalCenter: parent.verticalCenter
                        text: row.modelData.mark
                        font.pixelSize: 16
                    }

                    Column {
                        x: 76
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - 92

                        WText {
                            width: parent.width
                            elide: Text.ElideRight
                            text: row.modelData.language
                        }

                        WText {
                            width: parent.width
                            elide: Text.ElideRight
                            text: row.modelData.name
                            color: Looks.colors.subfg
                            font.pixelSize: 12
                        }
                    }

                    MouseArea {
                        id: area

                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: {
                            root.board.use(row.index);
                            root.dismiss();
                        }
                    }
                }
            }
        }

        Rectangle {
            anchors.bottom: parent.bottom
            width: parent.width
            height: 48
            color: Looks.colors.bgPanelFooter

            WBorderlessButton {
                x: 8
                anchors.verticalCenter: parent.verticalCenter
                implicitHeight: 32
                implicitWidth: more.implicitWidth + 24
                onClicked: {
                    root.dismiss();
                    root.services.session.openSettings("language");
                }

                contentItem: WText {
                    id: more

                    horizontalAlignment: Text.AlignHCenter
                    text: root.tr("More keyboard settings")
                }
            }
        }
    }
}
