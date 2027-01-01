pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland

// Minimal fallback popup overlay shown only when an active profile replaces Drawers (provides bar)
// without providing its own notifications slot, so notifications are never silently dropped.
// Maps zero layer surfaces while there are no active popups.
// qmllint disable uncreatable-type
PanelWindow {
    // qmllint enable uncreatable-type
    id: root

    required property var services

    readonly property var place: Quickshell.screens.find(s => root.services?.notifications.popupsOn(s.name).length > 0) ?? null
    readonly property var popups: root.place ? root.services.notifications.popupsOn(root.place.name) : []

    screen: root.place
    visible: popups.length > 0
    color: "transparent"
    implicitWidth: 340
    implicitHeight: Math.min(480, Math.max(1, listCol.implicitHeight + 24))

    anchors {
        top: true
        right: true
    }

    WlrLayershell.margins.top: 40
    WlrLayershell.margins.right: 12

    WlrLayershell.namespace: "muda-fallback-notifs"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.exclusionMode: ExclusionMode.Ignore
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    Column {
        id: listCol

        anchors {
            top: parent.top
            left: parent.left
            right: parent.right
            margins: 12
        }
        spacing: 8

        Repeater {
            model: root.popups

            Rectangle {
                id: card

                required property var modelData

                width: listCol.width
                height: textCol.implicitHeight + 20
                radius: 10
                color: "#e6181926"
                border {
                    width: 1
                    color: "#363a4f"
                }

                Column {
                    id: textCol

                    anchors {
                        left: parent.left
                        right: parent.right
                        top: parent.top
                        margins: 10
                    }
                    spacing: 4

                    Text {
                        width: parent.width
                        elide: Text.ElideRight
                        textFormat: Text.PlainText
                        text: card.modelData.summary || card.modelData.appName || "Notification"
                        color: "#cad3f5"
                        font {
                            pixelSize: 12
                            bold: true
                        }
                    }

                    Text {
                        visible: text !== ""
                        width: parent.width
                        wrapMode: Text.WordWrap
                        maximumLineCount: 3
                        elide: Text.ElideRight
                        textFormat: Text.PlainText
                        text: card.modelData.words
                        color: "#a5adcb"
                        font.pixelSize: 11
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.services.notifications.dismissPopup(card.modelData.id)
                }
            }
        }
    }
}
