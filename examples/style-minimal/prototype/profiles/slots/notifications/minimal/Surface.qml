// From: prototype/profiles/new-part.sh notifications minimal, then filled in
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

    property bool open: false
    readonly property bool surfaceReady: true
    readonly property bool mustMap: false
    readonly property string surfaceNamespace: WlrLayershell.namespace
    readonly property int reportedExclusiveZone: 0
    readonly property string screenName: root.screen ? root.screen.name : ""
    readonly property bool mine: root.services.wm.focusedMonitor === root.screenName
    readonly property var shown: root.open ? root.services.notifications.list : root.mine ? root.services.notifications.popups : []

    function close(): void {
        root.bus.close("notifications", root.screenName);
    }

    visible: root.committed && (root.open || root.shown.length > 0)
    color: "transparent"
    anchors { top: true; bottom: true; left: true; right: true }
    mask: Region { item: root.open ? everywhere : list }

    WlrLayershell.namespace: "muda-proto-notifications-minimal"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: root.open ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    Connections {
        target: root.bus

        function onSlotOpenChanged(slot: string, screenName: string, isOpen: bool): void {
            if (slot === "notifications" && (screenName === "" || screenName === root.screenName))
                root.open = isOpen;
        }
    }

    MouseArea {
        id: everywhere

        anchors.fill: parent
        enabled: root.open
        focus: root.open
        Keys.onEscapePressed: root.close()
        onClicked: root.close()
    }

    ListView {
        id: list

        anchors { top: parent.top; right: parent.right; margins: 12 }
        width: Math.min(360, root.width - 24)
        height: Math.min(contentHeight, root.height - 24)
        spacing: 8
        clip: true
        model: root.shown

        header: Item {
            width: list.width
            height: root.open ? 40 : 0
            visible: root.open

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: root.services.i18n.tr(list.count > 0 ? "Notifications" : "No notifications")
                color: root.tokens.fg
                font.family: root.tokens.fontFamily
                font.pixelSize: 15
            }

            Key {
                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                visible: list.count > 0
                tokens: root.tokens
                text: root.services.i18n.tr("Clear all")
                onPressed: root.services.notifications.clearAll()
            }
        }

        delegate: Rectangle {
            id: card

            required property var modelData

            width: list.width
            height: words.implicitHeight + 28
            radius: root.tokens.radius ?? 16
            color: root.tokens.surface
            border { width: 1; color: root.tokens.border }

            MouseArea {
                anchors.fill: parent
                onClicked: root.services.notifications.invokeAction(card.modelData.id, "default")
            }

            Column {
                id: words

                anchors { left: parent.left; right: gone.left; top: parent.top; margins: 14 }
                spacing: 4

                Text {
                    width: parent.width
                    text: card.modelData.summary
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    color: root.tokens.fg
                    font { family: root.tokens.fontFamily; pixelSize: 15; bold: true }
                }

                Text {
                    width: parent.width
                    visible: text !== ""
                    text: card.modelData.words
                    textFormat: Text.PlainText
                    wrapMode: Text.Wrap
                    maximumLineCount: 4
                    elide: Text.ElideRight
                    color: root.tokens.muted
                    font { family: root.tokens.fontFamily; pixelSize: 14 }
                }
            }

            Key {
                id: gone

                anchors { right: parent.right; top: parent.top; margins: 8 }
                tokens: root.tokens
                text: "×"
                onPressed: root.open ? root.services.notifications.dismiss(card.modelData.id) : root.services.notifications.dismissPopup(card.modelData.id)
            }
        }
    }
}
