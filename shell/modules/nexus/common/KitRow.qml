// SPDX-License-Identifier: GPL-3.0-or-later
// From: the rows of this folder, where each had it
import QtQuick
import QtQuick.Layouts
import qs.modules.nexus

ConnectedRect {
    id: root

    property string kitName
    property real plainHeight
    readonly property bool useKit: kit.used
    readonly property alias kitItem: kit.item

    useKitChrome: root.useKit
    Layout.fillWidth: true
    implicitHeight: root.useKit ? kit.implicitHeight : root.plainHeight

    KitLoader {
        id: kit

        row: root
        name: root.kitName
    }
}
