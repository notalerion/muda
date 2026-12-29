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

        Repeater {
            model: root.updates?.pacnew ?? []

            ColumnLayout {
                id: file

                required property string modelData
                required property int index
                readonly property bool open: root.shown?.file === modelData

                Layout.fillWidth: true
                spacing: Tokens.spacing.extraSmall / 2

                RowButton {
                    first: file.index === 0
                    last: file.index === root.updates.pacnew.length - 1 && !file.open
                    icon: "description"
                    text: file.modelData.replace(/\.pacnew$/, "")
                    subtext: Tr.tr("Show what is different")
                    trailingIcon: file.open ? "expand_less" : "expand_more"
                    disabled: root.updates.busy
                    onClicked: file.open ? root.updates.difference = null : root.updates.showDifference(file.modelData)
                }

                ConnectedRect {
                    visible: file.open
                    Layout.fillWidth: true
                    implicitHeight: words.implicitHeight + Tokens.padding.medium * 2
                    clip: true

                    StyledText {
                        id: words

                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.margins: Tokens.padding.largeIncreased
                        text: root.shown?.text || Tr.tr("They are the same")
                        textFormat: Text.PlainText
                        font.family: "monospace"
                        wrapMode: Text.WrapAnywhere
                    }
                }

                RowButton {
                    visible: file.open
                    icon: "person"
                    text: Tr.tr("Keep mine")
                    subtext: Tr.tr("The new version is deleted")
                    onClicked: root.updates.settle(file.modelData, false)
                }

                RowButton {
                    visible: file.open
                    last: true
                    icon: "new_releases"
                    text: Tr.tr("Take the new one")
                    subtext: Tr.tr("Yours stays beside it, with the date in its name")
                    onClicked: root.updates.settle(file.modelData, true)
                }
            }
        }
    }
}
