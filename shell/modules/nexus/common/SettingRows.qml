// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at Group.qml. A group that is made of one RowTable
import qs.modules.nexus.common

Group {
    property alias table: lines.table
    property alias page: lines.page
    property alias nState: lines.nState
    property alias values: lines.values
    property alias keep: lines.keep
    property alias everywhere: lines.everywhere
    property alias disabled: lines.disabled

    RowTable {
        id: lines
    }
}
