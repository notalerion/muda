// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import qs.pieces
import qs.modules.nexus
import qs.modules.nexus.common

PageBase {
    id: root

    readonly property var st: SettingsKit.services?.storage ?? null

    title: Tr.tr("Largest files")
    isSubPage: true

    Component.onCompleted: root.st?.seek(root.st.kind)
    Component.onDestruction: root.st?.leave()

    Connections {
        target: root.st

        function onTickedChanged(): void {
            move.sure = false;
        }
    }

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        Group {
            first: true

            RowButton {
                visible: (root.st?.folder ?? "") !== ""
                icon: "folder_open"
                text: Tr.tr("Open the folder")
                subtext: root.st?.shown(root.st.folder) ?? ""
                onClicked: SettingsKit.services.devices.openPath(root.st.folder)
            }

            ConfirmRow {
                id: move

                action: root.st?.moving ? Tr.tr("Moving...") : Tr.tr("Move the chosen ones into the bin")
                question: Tr.tr("Press again to move them into the bin")
                subtext: root.st?.tickedRows.length ? root.st.binQuestion : Tr.tr("Nothing chosen")
                disabled: !root.st?.tickedRows.length || root.st.seeking || root.st.moving
                onConfirmed: root.st.moveTicked()
            }

            ConfirmRow {
                visible: (root.st?.movedText ?? "") !== ""
                action: Tr.tr("Empty the bin")
                question: Tr.trN("Press again to delete the %n thing in it for good", "Press again to delete all %n things in it for good", root.st?.temporary?.bin ?? 0)
                subtext: [root.st?.movedText, root.st?.binWhere].filter(Boolean).join(". ")
                about: root.st?.temporary?.binToken
                disabled: !root.st?.binSeen
                onConfirmed: root.st.emptyBin(about)
            }

            NoteText {
                bad: true
                text: root.st?.error ?? ""
            }
        }

        Group {
            title: Tr.tr("The largest first")

            Repeater {
                model: KeyedRows {
                    objectProp: "path"
                    rows: root.st?.largest ?? []
                }

                ToggleRow {
                    required property var modelData

                    disabled: modelData.kept !== ""
                    text: root.st.nameOf(modelData)
                    subtext: `${root.st.size(modelData.size)}  ·  ${root.st.about(modelData)}`
                    checked: root.st.ticked.includes(modelData.path)
                    onToggled: root.st.tick(modelData.path, checked)
                }
            }

            NoteText {
                text: root.st?.seekText ?? ""
            }
        }
    }
}
