// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at the eight rows beside it, each had this for itself
import QtQuick

KitPart {
    id: root

    required property Item row

    anchors.fill: parent
    given: ({ control: root.row })

    RowPlace {
        row: root.row
        ownWidth: root.used ? root.item?.ownWidth ?? -1 : -1
    }
}
