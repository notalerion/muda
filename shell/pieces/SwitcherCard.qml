// SPDX-License-Identifier: GPL-3.0-or-later
// From: prototype/profiles/slots/altTab, where each style had its own
// One window of Alt+Tab, without a look: `entry` is what services.switcher.rows gives, `content` the SwitcherContent it lies in,
// or what has its services, panelVisible, headerHeight and switcher (the free part after a snap).
import QtQuick

Item {
    id: root

    required property var content
    required property var entry

    property alias cursorShape: mouse.cursorShape
    readonly property var services: root.content.services
    readonly property var toplevel: root.entry.win
    readonly property bool panelVisible: root.content.panelVisible
    readonly property int headerHeight: root.content.headerHeight
    readonly property string address: String(root.toplevel?.address ?? "")
    readonly property string title: String(root.toplevel?.title ?? "")
    readonly property string appId: String(root.toplevel?.appId ?? "")
    readonly property bool isMinimized: Boolean(root.toplevel?.isMinimized)
    readonly property bool selected: root.content.switcher.isChosen(root.address, root.entry.flatIndex)
    readonly property bool hovered: root.content.switcher.pointerMoved && hover.hovered

    function fitted(room: size): size {
        const width = Number(root.toplevel?.width) || 240;
        const height = Number(root.toplevel?.height) || 150;
        const by = Math.min(Math.max(1, room.width) / width, Math.max(1, room.height) / height);
        return Qt.size(Math.max(1, Math.round(width * by)), Math.max(1, Math.round(height * by)));
    }

    function pick(): void {
        root.content.switcher.pick(root.address, root.entry.flatIndex);
    }

    function closeWindow(): void {
        root.content.switcher.closeWindow(root.address, root.entry.flatIndex);
    }

    width: root.entry.cardWidth
    height: root.entry.cardHeight
    implicitWidth: root.width
    implicitHeight: root.height

    onHoveredChanged: {
        if (root.hovered)
            root.content.switcher.hover(root.entry.flatIndex);
    }

    HoverHandler {
        id: hover
    }

    MouseArea {
        id: mouse

        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.MiddleButton
        onClicked: event => {
            if (event.button === Qt.MiddleButton)
                root.closeWindow();
            else
                root.pick();
        }
    }
}
