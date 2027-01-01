// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import qs.modules.nexus
import qs.modules.nexus.common

// One file or folder at different times
PageBase {
    id: root

    readonly property var care: SettingsKit.services?.care ?? null
    readonly property var file: root.care?.file ?? null
    // The version whose buttons are open
    property string opened: ""

    title: Tr.tr("Previous versions")
    isSubPage: true
    Component.onCompleted: root.care?.takeWanted()

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        Lead {
            text: root.file?.path.split("/").pop() ?? Tr.tr("Choose a file in the file manager: right click, Previous versions")
        }

        NoteText {
            text: root.file?.path ?? ""
            textFormat: Text.PlainText
        }

        NoteText {
            text: root.care?.searching ? Tr.tr("One moment...") : root.care?.restored ? Tr.tr("Brought back: %1").arg(root.care.restored) : root.file?.versions?.length === 0 && !root.care?.error ? Tr.tr("No copy has it. It was made after the last backup, or it is left out.") : ""
        }

        NoteText {
            bad: true
            text: root.care?.error ?? ""
        }

        Group {
            visible: (root.file?.versions?.length ?? 0) > 0

            Repeater {
                model: root.file?.versions ?? []

                FoldRow {
                    id: version

                    required property var modelData
                    readonly property bool off: Boolean(root.care?.searching)

                    function bring(way: string): void {
                        root.care.restore(version.modelData.copy, root.file.path, way);
                    }

                    icon: root.file.folder ? "folder" : "history"
                    text: root.care.when(version.modelData.time)
                    subtext: [version.modelData.size >= 0 ? root.care.size(version.modelData.size) : "", version.modelData.same ? Tr.tr("as it is now") : ""].filter(Boolean).join(" · ")
                    open: root.opened === version.modelData.copy
                    actions: [
                        { icon: "visibility", text: Tr.tr("Open"), off: version.off, run: () => version.bring("look") },
                        { icon: "file_copy", text: Tr.tr("Copy beside"), off: version.off, run: () => version.bring("beside") },
                        { icon: "settings_backup_restore", text: Tr.tr("Bring back"), off: version.off, run: () => version.bring("here") }
                    ]
                    onClicked: root.opened = version.open ? "" : version.modelData.copy
                }
            }

            NoteText {
                text: Tr.tr("Nothing is overwritten: the one of now stays, with \"before\" and the date in its name.")
            }
        }
    }
}
