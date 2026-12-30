// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

// The copies, newest first, and what is in one
Column {
    id: root

    property var kit: null
    property var services: null
    readonly property var care: root.services?.care ?? null

    signal opened(view: string)

    spacing: 18

    function tr(text: string): string {
        return root.kit ? root.kit.tr(text) : text;
    }
    readonly property var shown: root.care?.shown ?? null
    readonly property bool atTop: root.shown?.path === root.care?.backup.home || root.shown?.path === "/"

    onCareChanged: {
        if (root.care && !root.care.copies)
            root.care.loadCopies();
    }

    Words {
        kit: root.kit
        text: root.care?.searching ? root.tr("One moment...") : root.care?.restored ? root.tr("Brought back: %1").arg(root.care.restored) : ""
    }
    Words {
        kit: root.kit
        bad: true
        text: root.care?.error ?? ""
    }
    Group {
        kit: root.kit
        title: root.shown ? root.tr("In this copy") : root.tr("Copies, newest first")

        Line {
            visible: root.shown !== null
            kit: root.kit
            title: root.shown?.path ?? ""
            actions: [
                { text: root.atTop ? root.tr("All copies") : root.tr("Up"), run: () => root.atTop ? root.care.shown = null : root.care.browse(root.shown.copy, root.shown.path.replace(/\/[^/]+$/, "") || "/") },
                { text: root.tr("Bring it back beside"), off: Boolean(root.care?.searching), run: () => root.care.restore(root.shown.copy, root.shown.path, "beside") }
            ]
        }
        Repeater {
            model: root.shown ? [] : root.care?.copies ?? []

            Line {
                id: copy

                required property var modelData

                kit: root.kit
                icon: "history"
                title: root.care.when(copy.modelData.time)
                sub: root.tr("%1 files, %2").arg(copy.modelData.files).arg(root.care.size(copy.modelData.size))
                clickable: true
                onClicked: root.care.browse(copy.modelData.id, copy.modelData.folders.length === 1 ? copy.modelData.folders[0] : root.care.backup.home)
            }
        }
        Repeater {
            model: root.shown?.entries ?? []

            Line {
                id: entry

                required property var modelData

                kit: root.kit
                icon: entry.modelData.folder ? "folder" : "draft"
                title: entry.modelData.name
                value: entry.modelData.folder ? "" : root.care.size(entry.modelData.size)
                clickable: true
                onClicked: {
                    if (entry.modelData.folder) {
                        root.care.browse(root.shown.copy, entry.modelData.path);
                    } else {
                        root.care.versions(entry.modelData.path);
                        root.opened("versions");
                    }
                }
            }
        }
    }
}
