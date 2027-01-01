// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at the rows of errors and reports in privacy/DiagnosticsPage.qml and at Line.qml of the style nothing
// A row that opens in its place. actions: [{ text, icon, bad, off, run }]
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.Scheme
import qs.pieces
import qs.modules.nexus

ColumnLayout {
    id: root

    property string icon
    property string picture // of an app; a style may show it
    property string text
    property string subtext
    property string value
    property var actions: []
    property bool open: false
    property bool bad: false
    property bool acts: root.open
    property string trailingIcon: root.open ? "expand_less" : "expand_more"
    property bool first: (root.parent as GroupRows)?.firstRow === root
    property bool last: (root.parent as GroupRows)?.lastRow === root
    readonly property bool inset: Boolean((root.parent as GroupRows)?.joined)
    default property Component body

    readonly property bool useKit: kitLoader.used
    readonly property var openActions: root.acts && !root.useKit ? root.actions : []

    signal clicked

    z: contents.z
    Layout.fillWidth: true
    spacing: root.inset ? 0 : Tokens.spacing.extraSmall / 2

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
                inset: root.inset
                first: root.first
                last: root.last && !root.open && root.openActions.length === 0
                icon: root.icon
                picture: root.picture
                text: root.text
                label.wrapMode: Text.WordWrap
                subtext: [root.value, root.subtext].filter(Boolean).join("  ·  ")
                subLabel.color: root.bad ? Colours.palette.error : Colours.palette.onSurfaceVariant
                trailingIcon: root.trailingIcon
                onClicked: root.clicked()
            }
        }
    }

    Loader {
        id: contents

        z: contents.item?.z ?? 0
        Layout.fillWidth: true
        active: root.open
        visible: active
        sourceComponent: root.body
    }

    Repeater {
        model: KeyedRows {
            objectProp: "text"
            rows: root.openActions
        }

        RowButton {
            required property var modelData
            required property int index

            inset: root.inset
            last: root.last && index === root.openActions.length - 1
            icon: modelData.icon ?? ""
            text: modelData.text
            disabled: Boolean(modelData.off)
            onClicked: modelData.run()
        }
    }
}
