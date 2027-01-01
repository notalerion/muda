// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import qs.components
import qs.components.controls

// A row of round choices, all of them in sight. choices: [{ text, value }]
KitRow {
    id: root

    property string label
    property string subtext
    property string fallbackText
    property var choices: []
    property var value: null

    readonly property var menuItems: root.choices
    readonly property var active: root.choices.find(c => c.value === root.value) ?? null

    signal picked(value: var)
    signal selected(item: var)

    onSelected: item => root.picked(item.value)
    z: root.kitItem?.expanded ? 10 : 0

    kitName: "SelectRow"
    plainHeight: body.implicitHeight + Tokens.padding.medium * 2
    opacity: root.enabled || root.useKit ? 1 : 0.5

    ColumnLayout {
        id: body

        visible: !root.useKit
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.leftMargin: Tokens.padding.largeIncreased
        anchors.rightMargin: Tokens.padding.largeIncreased
        spacing: Tokens.spacing.small

        StyledText {
            Layout.fillWidth: true
            visible: text !== ""
            text: root.label
            font: Tokens.font.body.small
            elide: Text.ElideRight
        }

        Flow {
            Layout.fillWidth: true
            spacing: Tokens.spacing.small

            Repeater {
                model: root.choices

                TextButton {
                    required property var modelData

                    type: TextButton.Tonal
                    checked: modelData.value === root.value
                    text: modelData.text
                    onClicked: root.picked(modelData.value)
                }
            }
        }
    }
}
