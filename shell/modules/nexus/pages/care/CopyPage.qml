// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import qs.modules.nexus
import qs.modules.nexus.common

// The copies, and what is in one
PageBase {
    id: root

    readonly property var care: SettingsKit.services?.care ?? null
    readonly property var shown: root.care?.shown ?? null

    property int rows: 100

    onShownChanged: root.rows = 100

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
            id: pageNote

            bad: true
            text: root.care?.error ?? ""
        }

        Group {
            first: pageNote.text === ""
            title: root.shown ? `${root.care.shownTime}  ·  ${root.shown.path}` : Tr.tr("Copies, newest first")

            RowButton {
                visible: root.shown !== null
                icon: "arrow_upward"
                text: root.care?.atTop ? Tr.tr("All copies") : Tr.tr("Folder above")
                onClicked: root.care.goUp()
            }

            Repeater {
                model: root.shown ? [] : root.care?.copies ?? []

                NavRow {
                    required property var modelData

                    icon: "history"
                    text: root.care.when(modelData.time)
                    subtext: root.care.copyFacts(modelData)
                    onClicked: root.care.openCopy(modelData)
                }
            }

            Repeater {
                model: (root.shown?.entries ?? []).slice(0, root.rows)

                NavRow {
                    required property var modelData

                    icon: modelData.folder ? "folder" : "draft"
                    text: modelData.name
                    subtext: root.care.entryFacts(modelData)
                    onClicked: {
                        if (root.care.openEntry(modelData))
                            root.nState.openSubPage("care/VersionsPage.qml");
                    }
                }
            }

            RowButton {
                visible: (root.shown?.entries?.length ?? 0) > root.rows
                icon: "expand_more"
                text: Tr.tr("Show more")
                onClicked: root.rows += 100
            }
        }

        Group {
            visible: root.shown !== null
            title: Tr.tr("This folder")

            RowButton {
                icon: "restore_page"
                text: Tr.tr("Bring the whole folder back")
                subtext: Tr.tr("Beside the one that is there now, with the date in its name")
                disabled: Boolean(root.care?.searching)
                onClicked: root.care.restore(root.shown.copy, root.shown.path, "beside")
            }
        }
    }
}
