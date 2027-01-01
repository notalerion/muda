// SPDX-License-Identifier: GPL-3.0-or-later
// From: styles/windows/PowerButton.qml
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import "../../../styles/windows"

WBorderlessButton {
    id: root

    required property var stopAfter
    property string says: ""

    Accessible.name: root.says
    implicitHeight: 28
    leftPadding: 6
    rightPadding: 6

    onClicked: {
        if (root.stopAfter.on) {
            root.stopAfter.cancel();
            return;
        }
        times.model = root.stopAfter.choices();
        menu.visible = !menu.visible;
    }

    contentItem: Row {
        spacing: 6

        FluentIcon {
            anchors.verticalCenter: parent.verticalCenter
            icon: "timer"
            implicitSize: 16
            monochrome: true
        }

        WText {
            anchors.verticalCenter: parent.verticalCenter
            visible: Boolean(root.stopAfter?.on)
            text: root.stopAfter?.status ?? ""
        }

        FluentIcon {
            anchors.verticalCenter: parent.verticalCenter
            visible: Boolean(root.stopAfter?.on)
            icon: "dismiss"
            implicitSize: 12
            monochrome: true
        }
    }

    WMenu {
        id: menu

        focus: true
        downDirection: true
        x: root.width - menu.implicitWidth + menu.margins
        y: root.height - menu.margins

        Instantiator {
            id: times

            model: []
            delegate: Action {
                required property var modelData

                text: modelData.text
                onTriggered: root.stopAfter.choose(modelData.value)
            }
            onObjectAdded: (index, action) => menu.insertAction(index, action)
            onObjectRemoved: (index, action) => menu.removeAction(action)
        }
    }
}
