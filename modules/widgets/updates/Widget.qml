// SPDX-License-Identifier: GPL-3.0-or-later
// Only shows what services.updates knows; looking for updates and installing them is its work
pragma ComponentBehavior: Bound

import QtQuick
import "../kit"

Item {
    id: root

    property var w
    readonly property var updates: root.w.services.updates ?? null
    readonly property bool there: Boolean(root.updates?.available) && root.updates.level !== "none"
    readonly property var names: [...(root.updates?.system ?? []), ...(root.updates?.aur ?? []), ...(root.updates?.flatpak ?? [])]

    Component.onCompleted: {
        if (root.updates && !root.updates.ready)
            root.updates.refresh?.();
    }

    Column {
        visible: root.there
        width: parent.width
        spacing: 4

        Txt {
            width: parent.width
            strong: true
            font.pixelSize: 14
            text: root.updates?.headline ?? ""
        }
        Txt {
            width: parent.width
            sub: true
            wrapMode: Text.Wrap
            maximumLineCount: 1
            text: root.updates?.lookedText || root.updates?.sentence || ""
        }
    }

    Btn {
        y: root.w.small ? parent.height - height : 48
        visible: root.there
        text: root.w.tr("Open")
        icon: "open_in_new"
        onClicked: root.w.services.session.openSettings("updates")
    }

    Rows {
        anchors.fill: parent
        anchors.topMargin: 88
        visible: root.there && !root.w.small
        spacing: 0
        model: root.names

        delegate: Txt {
            required property var modelData

            width: ListView.view.width
            height: 24
            text: modelData.name ?? String(modelData)
        }
    }

    Empty {
        visible: !root.there
        icon: "update"
        text: root.w.tr("Updates are not available here")
    }
}
