// SPDX-License-Identifier: GPL-3.0-or-later
// From: GamesPage.qml beside it; Settings > Gaming > Captures of Windows 11
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import qs.modules.nexus
import qs.modules.nexus.common
import qs.utils

PageBase {
    id: root

    readonly property var capture: SettingsKit.services.capture

    title: Tr.tr("Screenshots & recordings")

    component FolderRows: Group {
        id: side

        required property string folder
        required property string usual

        signal change
        signal reset

        RowButton {
            icon: "folder"
            text: Tr.tr("Change the folder")
            subtext: Paths.shortenHome(side.folder)
            onClicked: side.change()
        }

        RowButton {
            visible: side.folder !== side.usual
            icon: "history"
            text: Tr.tr("Use the usual folder again")
            subtext: Paths.shortenHome(side.usual)
            onClicked: side.reset()
        }
    }

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        FolderRows {
            first: true
            title: Tr.tr("Screenshots")
            folder: root.capture.shotsFolder
            usual: root.capture.usualShotsFolder
            onChange: root.capture.chooseShotsFolder()
            onReset: root.capture.set("shotsFolder", "")

            ToggleRow {
                icon.name: "photo_library"
                text: Tr.tr("Keep every screenshot as a file")
                subtext: Tr.tr("Off: it is only copied, and its notice has a button to save it")
                checked: root.capture.keepShots
                onToggled: root.capture.set("keepShots", checked)
            }
        }

        FolderRows {
            title: Tr.tr("Recordings")
            folder: root.capture.folder
            usual: root.capture.usualFolder
            onChange: root.capture.chooseFolder()
            onReset: root.capture.set("filmsFolder", "")
        }

        NoteText {
            text: Tr.tr("What is saved already stays where it is. While a chosen folder is gone, full or read only, the usual one is used and a notice says so.")
        }
    }
}
