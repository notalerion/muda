// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at KitLoader.qml. How wide a row is inside a Group; elsewhere its layout says it
import QtQuick

Binding {
    id: root

    required property Item row
    property real ownWidth: -1
    readonly property GroupRows group: root.row.parent as GroupRows

    target: root.row
    property: "width"
    value: root.ownWidth >= 0 ? root.ownWidth : root.group?.width ?? 0
    when: root.group !== null
}
