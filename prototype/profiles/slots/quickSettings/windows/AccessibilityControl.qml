// SPDX-License-Identifier: GPL-3.0-only
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../../../styles/windows"

ControlPage {
    id: root

    readonly property var sys: root.services?.system ?? null

    title: root.tr("Accessibility")
    settingsText: root.tr("More accessibility settings")
    settingsPage: "accessibility"
    fills: false

    Repeater {
        model: [
            { icon: "zoom-in", text: root.tr("Magnifier"), on: Boolean(root.sys?.magnifier), set: on => root.sys.setMagnifier(on) },
            { icon: "color", text: root.tr("Color filters"), on: Boolean(root.sys?.colorFilter), set: on => root.sys.setColorFilter(on) },
            { icon: "cursor", text: root.tr("Mouse keys"), on: Boolean(root.services?.access?.pointerKeys.on), set: on => root.services.access.pointerKeys.setOn(on) }
        ]

        delegate: RowLayout {
            id: row

            required property var modelData

            Layout.fillWidth: true
            Layout.preferredHeight: 48
            Layout.leftMargin: 12
            Layout.rightMargin: 12
            spacing: 14

            FluentIcon {
                genuine: true
                implicitSize: 16
                icon: row.modelData.icon
            }

            WText {
                Layout.fillWidth: true
                text: row.modelData.text
                font.pixelSize: Looks.font.pixelSize.large
            }

            WSwitch {
                checked: row.modelData.on
                Accessible.name: row.modelData.text
                onToggled: row.modelData.set(checked)
            }
        }
    }
}
