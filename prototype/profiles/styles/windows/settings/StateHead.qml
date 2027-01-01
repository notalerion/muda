// SPDX-License-Identifier: GPL-3.0-or-later
// From: pages/UpdatePage.qml of this style before 27827e4f, its head
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.pieces
import "pages"

FluentRow {
    id: root

    readonly property bool bad: Boolean(root.control?.bad)
    readonly property bool waits: ["restart_alt", "logout"].includes(root.control?.icon ?? "")
    readonly property var actions: root.control?.actions ?? []

    heading: String(root.control?.text ?? "")
    titleSize: 20
    titleWeight: Font.DemiBold
    implicitHeight: Math.max(88, root.usualHeight)
    endMargin: 0
    leading: NavIcon {
        page: root
        name: "update"
        size: 56

        Rectangle {
            visible: root.bad || root.waits
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            width: 20
            height: 20
            radius: 10
            color: root.bad ? root.kit.danger : root.kit.caution

            SettingsIcon {
                anchors.centerIn: parent
                size: 12
                name: "priority_high"
                color: root.kit.dark ? "#000000" : "#ffffff"
            }
        }
    }
    place: [
        Repeater {
            model: KeyedRows {
                objectProp: "text"
                rows: root.actions.filter(a => !a.main).concat(root.actions.filter(a => a.main))
            }

            PushButton {
                required property var modelData

                Layout.leftMargin: -12
                page: root
                primary: Boolean(modelData.main)
                enabled: !modelData.off
                text: modelData.text
                onClicked: modelData.run()
            }
        }
    ]

    LevelBar {
        x: 92
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 4
        width: Math.min(420, root.width - x)
        height: thick
        visible: Number(root.control?.level ?? -1) >= 0
        thick: 3
        kit: root.kit
        control: root.control
    }
}
