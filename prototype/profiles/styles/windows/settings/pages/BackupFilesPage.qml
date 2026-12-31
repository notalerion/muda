// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

// "Restore files": the copies, newest first, and what is in one
Page {
    id: root

    readonly property var care: root.services?.care ?? null
    readonly property var shown: root.care?.shown ?? null
    readonly property bool atTop: root.shown?.path === root.care?.backup.home || root.shown?.path === "/"

    property int rows: 100

    onShownChanged: root.rows = 100
    Component.onCompleted: root.care?.loadCopies()

    Label {
        page: root
        width: parent.width
        elide: Text.ElideMiddle
        font.weight: Font.DemiBold
        text: root.shown ? `${root.care.when(root.care.copies?.find(c => c.id === root.shown.copy)?.time ?? 0)}  ·  ${root.shown.path}` : root.tr("Choose a copy")
    }
    Label {
        page: root
        width: parent.width
        visible: text !== ""
        soft: true
        text: root.care?.searching ? root.tr("One moment...") : root.care?.restored ? root.tr("Restored: %1").arg(root.care.restored) : ""
    }
    ErrorLabel {
        page: root
        text: root.care?.error ?? ""
    }
    Row {
        spacing: 8
        bottomPadding: 8
        visible: root.shown !== null

        PushButton {
            page: root
            text: root.atTop ? root.tr("All copies") : root.tr("Up")
            onClicked: {
                if (root.atTop)
                    root.care.shown = null;
                else
                    root.care.browse(root.shown.copy, root.shown.path.replace(/\/[^/]+$/, "") || "/");
            }
        }
        PushButton {
            page: root
            enabled: !root.care?.searching
            text: root.tr("Restore this folder beside the present one")
            onClicked: root.care.restore(root.shown.copy, root.shown.path, "beside")
        }
    }
    Repeater {
        model: root.shown ? [] : root.care?.copies ?? []

        LinkRow {
            required property var modelData

            page: root
            icon: "history"
            title: root.care.when(modelData.time)
            sub: root.tr("%1 files, %2").arg(modelData.files).arg(root.care.size(modelData.size))
            onOpened: root.care.browse(modelData.id, modelData.folders.length === 1 ? modelData.folders[0] : root.care.backup.home)
        }
    }
    Repeater {
        model: (root.shown?.entries ?? []).slice(0, root.rows)

        LinkRow {
            required property var modelData

            page: root
            icon: modelData.folder ? "folder" : "draft"
            title: modelData.name
            sub: modelData.folder ? "" : `${root.care.size(modelData.size)} · ${root.care.when(modelData.time)}`
            onOpened: {
                if (modelData.folder) {
                    root.care.browse(root.shown.copy, modelData.path);
                } else {
                    root.care.versions(modelData.path);
                    root.go(1106, -1);
                }
            }
        }
    }
    PushButton {
        page: root
        visible: (root.shown?.entries?.length ?? 0) > root.rows
        text: root.tr("Show more")
        onClicked: root.rows += 100
    }
}
