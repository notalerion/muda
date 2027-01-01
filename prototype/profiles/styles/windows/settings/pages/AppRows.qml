// SPDX-License-Identifier: GPL-3.0-or-later
// From: shell/modules/nexus/pages/apps/AllApps.qml
import QtQuick
import Caelestia.Components
import qs.pieces

LazyListView {
    id: root

    property var page: null
    property alias rows: keyed.rows
    readonly property var view: root.page?.flickable ?? null

    width: root.page?.width ?? 0
    implicitHeight: root.contentHeight
    spacing: root.page?.spacing ?? 0
    estimatedItemHeight: 68
    cacheBuffer: 400
    removeDuration: 0
    tabInOrder: true
    useCustomViewport: true
    viewport: root.view ? Qt.rect(0, root.view.contentY - root.y, root.width, root.view.height) : Qt.rect(0, 0, 0, 0)

    model: KeyedRows {
        id: keyed

        objectProp: "id"
    }
}
