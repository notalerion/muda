// SPDX-License-Identifier: GPL-3.0-or-later
// The picture of an application from the shared lookup (services.apps). Never a letter.
import QtQuick

Image {
    id: root

    property var services: null
    // App ids, window classes, icon names or addresses. The first one known wins
    property list<string> names: []
    property bool active: true
    property bool broken: false

    readonly property var apps: root.services?.apps ?? null

    onNamesChanged: root.broken = false
    onStatusChanged: {
        if (root.status === Image.Error)
            root.broken = true;
    }

    source: {
        if (!root.active || !root.apps)
            return "";
        return root.broken ? root.apps.genericIcon : root.apps.iconForAny(root.names);
    }
    sourceSize: Qt.size(Math.ceil(root.width * 2), Math.ceil(root.height * 2))
    fillMode: Image.PreserveAspectFit
    smooth: true
    mipmap: true
    asynchronous: String(source).startsWith("file:") // image://icon/ only in the main thread: QIcon
}
