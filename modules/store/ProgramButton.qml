// SPDX-License-Identifier: GPL-3.0-or-later
// From: the Get.qml of the three styles: what the button of a program knows and does. A style draws it
import QtQuick

Rectangle {
    id: root

    property var store: null
    property string ident: ""
    property bool big: false
    readonly property var now: store.actionOf(ident)
    readonly property bool busy: now.busy
    readonly property bool still: now.still
    readonly property real part: busy ? now.progress : 0
    readonly property bool strong: now.state === "update" || big && now.state === "get"
    readonly property alias hovered: mouse.containsMouse
    readonly property alias pressed: mouse.pressed
    property alias cursorShape: mouse.cursorShape

    function use(): void {
        root.store.press(root.ident);
    }

    activeFocusOnTab: !still || activeFocus
    Accessible.role: Accessible.Button
    Accessible.name: `${now.text}, ${store.appById[ident]?.name ?? ""}`
    Accessible.onPressAction: use()
    Keys.onReturnPressed: event => event.isAutoRepeat || use()
    Keys.onEnterPressed: event => event.isAutoRepeat || use()
    Keys.onSpacePressed: event => event.isAutoRepeat || use()

    MouseArea {
        id: mouse

        anchors.fill: parent
        hoverEnabled: true
        onClicked: root.use()
    }
}
