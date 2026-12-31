// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at KitPage.qml, the same frame for a page of a style
import QtQuick
import qs.modules.nexus

PageBase {
    id: root

    isSubPage: true
    title: PageRegistry.pages[nState.currentPageIdx]?.label ?? ""

    FailedNote {
        width: root.cappedWidth
        page: root.nState.currentPageIdx
        inside: root.isSubPage
    }
}
