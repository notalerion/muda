// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import Caelestia.Scheme
import qs.components
import qs.components.controls
import qs.modules.nexus
import qs.modules.nexus.common

// Files under /etc that the user changed and a package has a new version of (.pacnew)
PageBase {
    id: root

    readonly property var updates: SettingsKit.services?.updates ?? null
    readonly property var shown: root.updates?.difference ?? null

    title: Tr.tr("Settings files with a new version")
    isSubPage: true

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        NoteText {
            text: root.updates?.pacnew.length > 0 ? Tr.tr("You changed these files, so an update did not replace them. Yours stay in use until you choose") : Tr.tr("None. When an update brings a new version of a file that you changed, it is shown here")
        }

        NoteText {
            bad: true
            text: root.updates?.error ?? ""
        }

        Group {
            Repeater {
                model: root.updates?.pacnew ?? []

                FoldRow {
                    id: file

                    required property string modelData

                    icon: "description"
                    text: file.modelData.replace(/\.pacnew$/, "")
                    subtext: file.open ? "" : Tr.tr("Show what is different")
                    open: root.shown?.file === file.modelData
                    actions: file.open ? [
                        { icon: "person", text: Tr.tr("Keep mine"), off: root.updates.busy, run: () => root.updates.settle(file.modelData, false) },
                        { icon: "new_releases", text: Tr.tr("Take the new one"), off: root.updates.busy, run: () => root.updates.settle(file.modelData, true) }
                    ] : []
                    onClicked: file.open ? root.updates.difference = null : root.updates.showDifference(file.modelData)

                    ColumnLayout {
                        spacing: 0

                        StyledText {
                            Layout.fillWidth: true
                            leftPadding: SettingsKit.numberValue("notePadding", Tokens.padding.small)
                            text: root.shown?.text || Tr.tr("They are the same")
                            textFormat: Text.PlainText
                            wrapMode: Text.WrapAnywhere
                            color: SettingsKit.colorValue("fg", Colours.palette.onSurface)
                            font: Qt.font({ family: SettingsKit.kit?.monoFont ?? "monospace", pixelSize: 12 })
                        }

                        NoteText {
                            text: `${Tr.tr("Keep mine")}: ${Tr.tr("The new version is deleted")}\n${Tr.tr("Take the new one")}: ${Tr.tr("Yours stays beside it, with the date in its name")}`
                        }
                    }
                }
            }
        }
    }
}
