// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import qs.pieces

Rectangle {
    id: root

    property var page: null
    property string text: ""
    property bool primary: false

    signal clicked

    function take(): void {
        area.forceActiveFocus(Qt.TabFocusReason);
    }

    implicitWidth: Math.max(96, label.implicitWidth + 24)
    implicitHeight: 32
    radius: 4
    opacity: root.enabled || root.primary ? 1 : 0.4
    color: {
        const k = root.page.kit;
        if (root.primary && !root.enabled)
            return k.dark === false ? "#37000000" : "#28ffffff";
        if (root.primary)
            return area.pressed ? k.accentPressed : area.containsMouse ? k.accentHover : k.accent;
        return area.pressed ? k.cardPressed : area.containsMouse ? k.cardHover : k.inputBg;
    }
    border.width: root.primary ? 0 : 1
    border.color: root.page.kit.inputBorder

    Label {
        id: label

        anchors.centerIn: parent
        page: root.page
        text: root.text
        color: root.primary && !root.enabled ? (root.page.kit.dark === false ? "#ffffff" : "#87ffffff") : root.primary ? root.page.kit.accentFg : root.page.kit.fg
    }

    TapArea {
        id: area

        anchors.fill: parent
        onClicked: root.clicked()
    }
}
