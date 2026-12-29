// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

Page {
    id: root

    Heading {
        page: root
        topPadding: 0
        text: root.tr("Lock screen")
    }
    LockRows { page: root }

    Heading {
        page: root
        visible: files.visible || wallet.visible
        text: root.tr("Privacy")
    }
    LinkRow {
        id: files

        page: root
        visible: Boolean(root.sys?.hasTool("kcm_recentFiles"))
        external: true
        icon: "history"
        title: root.tr("Activity history")
        sub: root.tr("Which apps remember opened files")
        onOpened: root.sys.openTool("kcm_recentFiles")
    }
    LinkRow {
        id: wallet

        page: root
        visible: Boolean(root.sys?.hasTool("kcm_wallet5") || root.sys?.hasTool("kcm_wallet"))
        external: true
        icon: "key"
        title: root.tr("Saved passwords")
        sub: root.tr("Where apps keep their passwords")
        onOpened: root.sys.openTool(root.sys.hasTool("kcm_wallet5") ? "kcm_wallet5" : "kcm_wallet")
    }
}
