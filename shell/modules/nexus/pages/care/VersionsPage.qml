// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import qs.components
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

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        StyledText {
            Layout.fillWidth: true
            Layout.leftMargin: Tokens.padding.small
            text: root.file?.path.split("/").pop() ?? ""
            textFormat: Text.PlainText
            font: Tokens.font.title.medium
            elide: Text.ElideMiddle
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

        Repeater {
            model: root.file?.versions ?? []

            ColumnLayout {
                id: version

                required property var modelData
                required property int index
                readonly property bool open: root.opened === version.modelData.copy

                Layout.fillWidth: true
                spacing: Tokens.spacing.extraSmall / 2

                RowButton {
                    first: version.index === 0
                    last: version.index === root.file.versions.length - 1 && !version.open
                    icon: root.file.folder ? "folder" : "history"
                    text: root.care.when(version.modelData.time)
                    subtext: [version.modelData.size >= 0 ? root.care.size(version.modelData.size) : "", version.modelData.same ? Tr.tr("as it is now") : ""].filter(Boolean).join(" · ")
                    trailingIcon: version.open ? "expand_less" : "expand_more"
                    onClicked: root.opened = version.open ? "" : version.modelData.copy
                }

                RowButton {
                    visible: version.open
                    icon: "visibility"
                    text: Tr.tr("Open")
                    subtext: Tr.tr("Only to look at; nothing changes")
                    disabled: Boolean(root.care?.searching)
                    onClicked: root.care.restore(version.modelData.copy, root.file.path, "look")
                }

                RowButton {
                    visible: version.open
                    icon: "settings_backup_restore"
                    text: Tr.tr("Bring it back")
                    subtext: root.file.now ? Tr.tr("The one of now stays too, with \"before\" and the date in its name") : Tr.tr("To where it was")
                    disabled: Boolean(root.care?.searching)
                    onClicked: root.care.restore(version.modelData.copy, root.file.path, "here")
                }

                RowButton {
                    visible: version.open
                    last: version.index === root.file.versions.length - 1
                    icon: "file_copy"
                    text: Tr.tr("Put a copy beside it")
                    disabled: Boolean(root.care?.searching)
                    onClicked: root.care.restore(version.modelData.copy, root.file.path, "beside")
                }
            }
        }
    }
}
