// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import qs.components
import qs.modules.nexus
import qs.modules.nexus.common

// The copies, and what is in one
PageBase {
    id: root

    readonly property var care: SettingsKit.services?.care ?? null
    readonly property var shown: root.care?.shown ?? null

    title: Tr.tr("Get files back")
    isSubPage: true
    Component.onCompleted: root.care?.loadCopies()

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        NoteText {
            text: root.care?.searching ? Tr.tr("One moment...") : root.care?.restored ? Tr.tr("Brought back: %1").arg(root.care.restored) : ""
        }

        NoteText {
            bad: true
            text: root.care?.error ?? ""
        }

        SectionHeader {
            first: true
            text: root.shown ? root.shown.path : Tr.tr("Copies, newest first")
        }

        RowButton {
            visible: root.shown !== null
            first: true
            icon: "arrow_upward"
            text: root.shown?.path === root.care?.backup.home || root.shown?.path === "/" ? Tr.tr("All copies") : Tr.tr("Folder above")
            onClicked: {
                const path = root.shown.path;
                if (path === root.care.backup.home || path === "/")
                    root.care.shown = null;
                else
                    root.care.browse(root.shown.copy, path.replace(/\/[^/]+$/, "") || "/");
            }
        }

        Repeater {
            model: root.shown ? [] : root.care?.copies ?? []

            NavRow {
                required property var modelData
                required property int index

                first: index === 0
                last: index === root.care.copies.length - 1
                icon: "history"
                text: root.care.when(modelData.time)
                subtext: Tr.tr("%1 files, %2").arg(modelData.files).arg(root.care.size(modelData.size))
                onClicked: root.care.browse(modelData.id, modelData.folders.length === 1 ? modelData.folders[0] : root.care.backup.home)
            }
        }

        Repeater {
            model: root.shown?.entries ?? []

            RowButton {
                required property var modelData
                required property int index

                last: index === root.shown.entries.length - 1
                icon: modelData.folder ? "folder" : "draft"
                text: modelData.name
                subtext: modelData.folder ? "" : `${root.care.size(modelData.size)} · ${root.care.when(modelData.time)}`
                trailingIcon: "chevron_right"
                onClicked: {
                    if (modelData.folder) {
                        root.care.browse(root.shown.copy, modelData.path);
                    } else {
                        root.care.versions(modelData.path);
                        root.nState.openSubPage(5);
                    }
                }
            }
        }

        SectionHeader {
            visible: root.shown !== null
            text: Tr.tr("This folder")
        }

        RowButton {
            visible: root.shown !== null
            first: true
            last: true
            icon: "restore_page"
            text: Tr.tr("Bring the whole folder back")
            subtext: Tr.tr("Beside the one that is there now, with the date in its name")
            disabled: Boolean(root.care?.searching)
            onClicked: root.care.restore(root.shown.copy, root.shown.path, "beside")
        }
    }
}
