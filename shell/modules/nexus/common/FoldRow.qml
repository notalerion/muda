// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at the rows of errors and reports in privacy/DiagnosticsPage.qml and at Line.qml of the style nothing
// A row that opens in its place. actions: [{ text, icon, bad, off, run }]
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import qs.modules.nexus

ColumnLayout {
    id: root

    property string icon
    property string text
    property string subtext
    property string value
    property var actions: []
    property bool open: false
    property bool first: (root.parent as GroupRows)?.firstRow === root
    property bool last: (root.parent as GroupRows)?.lastRow === root
    default property Component body

    readonly property bool useKit: kitLoader.used
    readonly property var openActions: root.open && !root.useKit ? root.actions : []

    signal clicked

    Layout.fillWidth: true
    spacing: Tokens.spacing.extraSmall / 2

    Item {
        Layout.fillWidth: true
        implicitHeight: root.useKit ? kitLoader.implicitHeight : plain.implicitHeight

        KitLoader {
            id: kitLoader

            row: root
            name: "FoldRow"
        }

        Loader {
            id: plain

            anchors.left: parent.left
            anchors.right: parent.right
            active: !root.useKit

            sourceComponent: RowButton {
                first: root.first
                last: root.last && !root.open
                icon: root.icon
                text: root.text
                subtext: [root.value, root.subtext].filter(Boolean).join("  ·  ")
                trailingIcon: root.open ? "expand_less" : "expand_more"
                onClicked: root.clicked()
            }
        }
    }

    Loader {
        Layout.fillWidth: true
        active: root.open
        visible: active
        sourceComponent: root.body
    }

    Repeater {
        model: root.openActions

        RowButton {
            required property var modelData
            required property int index

            last: root.last && index === root.openActions.length - 1
            icon: modelData.icon ?? ""
            text: modelData.text
            disabled: Boolean(modelData.off)
            onClicked: modelData.run()
        }
    }
}
