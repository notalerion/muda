// SPDX-License-Identifier: GPL-3.0-or-later
// From: prototype/profiles/slots/{screenshot,recorder}/windows, where it stood six times
// A button of a tool bar: `icon.name`, and `tip`, what it does in words
import QtQuick

WToolbarButton {
    id: root

    property string tip: ""
    property color tint: root.fgColor
    property int size: 16
    property bool genuine: true

    implicitWidth: 32

    contentItem: Item {
        FluentIcon {
            anchors.centerIn: parent
            icon: root.icon.name
            genuine: root.genuine
            implicitSize: root.size
            color: root.tint
        }
    }

    WToolTip {
        extraVisibleCondition: root.hovered && root.tip !== ""
        text: root.tip
    }
}
