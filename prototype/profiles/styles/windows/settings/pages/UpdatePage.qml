// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

Page {
    id: root

    readonly property var list: root.sys?.updates ?? []

    Item {
        width: root.width
        height: 80

        NavIcon {
            page: root
            anchors.verticalCenter: parent.verticalCenter
            name: "update"
            size: 48
        }
        Column {
            x: 68
            width: parent.width - x - button.width - 16
            anchors.verticalCenter: parent.verticalCenter

            Label {
                page: root
                width: parent.width
                font.pixelSize: 20
                font.weight: Font.DemiBold
                text: {
                    if (!root.sys?.canUpdate)
                        return root.tr("Updates come with your system");
                    if (root.sys.checkingUpdates)
                        return root.tr("Checking for updates...");
                    if (root.sys.updatesFailed)
                        return root.tr("Could not check for updates");
                    if (!root.sys.updatesChecked)
                        return root.tr("Check for the latest updates");
                    return root.list.length > 0 ? root.tr("Updates available: %1").arg(root.list.length) : root.tr("You're up to date");
                }
            }
            Label {
                page: root
                width: parent.width
                text: root.sys?.lastUpdateText ?? ""
                soft: true
                font.pixelSize: 12
            }
        }
        PushButton {
            id: button

            readonly property bool install: root.list.length > 0

            page: root
            primary: true
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            visible: Boolean(root.sys?.canUpdate)
            enabled: !root.sys?.checkingUpdates
            text: install ? root.tr("Install all") : root.tr("Check for updates")
            onClicked: install ? root.sys.installUpdates() : root.sys.checkUpdates()
        }
    }

    Repeater {
        model: root.list

        ValueRow {
            required property var modelData

            page: root
            title: modelData.name
            value: modelData.from + " → " + modelData.to
        }
    }
}
