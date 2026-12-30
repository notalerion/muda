// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

Page {
    id: root

    LinkRow {
        page: root
        icon: "computer"
        title: root.tr("Device Manager")
        sub: root.tr("Devices of this computer and their drivers")
        onOpened: root.go(1076, -1)
    }
    LinkRow {
        page: root
        external: true
        icon: "storage"
        title: root.tr("Disk Management")
        sub: root.tr("Drives and partitions")
        onOpened: root.services.session.execApp("diskManagement")
    }
    LinkRow {
        page: root
        icon: "build"
        external: true
        title: root.tr("Services")
        sub: root.tr("What runs in the background, open ports")
        onOpened: root.services.session.execApp("services")
    }
    LinkRow {
        page: root
        icon: "folder"
        title: root.tr("Storage")
        sub: root.tr("Storage space, temporary files")
        onOpened: root.go(1023, -1)
    }
    LinkRow {
        page: root
        external: true
        icon: "speed"
        title: root.tr("Task Manager")
        sub: root.tr("Programs, processes, performance")
        onOpened: root.services.session.execApp("taskManager")
    }
}
