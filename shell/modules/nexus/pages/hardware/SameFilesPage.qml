// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at LargestPage.qml beside this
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

    readonly property var same: SettingsKit.services?.storage?.same ?? null
    readonly property var places: ({
            documents: Tr.tr("Documents"), pictures: Tr.tr("Pictures"), music: Tr.tr("Music"), videos: Tr.tr("Videos"),
            downloads: Tr.tr("Downloads"), desktop: Tr.tr("Desktop"), other: Tr.tr("Other files of yours")
        })

    title: Tr.tr("Files that are there twice")
    isSubPage: true

    Component.onCompleted: root.same?.open()
    Component.onDestruction: root.same?.leave()

    Connections {
        target: root.same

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
            title: Tr.tr("Where to look")

            Repeater {
                model: root.same?.folders ?? []

                ToggleRow {
                    required property var modelData

                    disabled: !root.same.idle
                    text: root.places[modelData.kind] ?? modelData.kind
                    subtext: root.same.place(modelData.path)
                    checked: root.same.kinds.includes(modelData.kind)
                    onToggled: root.same.lookIn(modelData.kind, checked)
                }
            }

            NoteText {
                text: root.same?.leftOutText ?? ""
            }

            RowButton {
                icon: root.same?.seeking ? "close" : "search"
                text: root.same?.seeking ? Tr.tr("Stop") : Tr.tr("Search")
                subtext: root.same?.seekText ?? ""
                disabled: !root.same?.seeking && !root.same?.canSeek
                onClicked: root.same.seeking ? root.same.stop() : root.same.seek()
            }

            NoteText {
                bad: true
                text: root.same?.error ?? ""
            }
        }

        Group {
            visible: (root.same?.groups.length ?? 0) > 0 || (root.same?.movedText ?? "") !== ""

            ChoiceRow {
                visible: (root.same?.groups.length ?? 0) > 0
                label: Tr.tr("What stays")
                choices: root.same?.ways ?? []
                value: root.same?.kept
                onPicked: value => root.same.keep(value)
            }

            ConfirmRow {
                id: move

                visible: (root.same?.groups.length ?? 0) > 0
                action: root.same?.moving ? Tr.tr("Comparing and moving...") : Tr.tr("Move the chosen ones into the bin")
                question: Tr.tr("Press again to move them into the bin")
                subtext: root.same?.going.length ? root.same.question : Tr.tr("Nothing chosen")
                disabled: !root.same?.idle || !root.same.going.length
                onConfirmed: root.same.moveTicked()
            }

            NoteText {
                text: root.same?.movedText ?? ""
            }

            NoteText {
                bad: true
                text: root.same?.stayedText ?? ""
            }
        }

        Repeater {
            model: KeyedRows {
                objectProp: "id"
                rows: root.same?.groups ?? []
            }

            Group {
                id: group

                required property var modelData
                readonly property string picture: root.same.pictureOf(group.modelData.files[0])

                title: root.same.titleOf(group.modelData)

                Image {
                    visible: group.picture !== "" && status !== Image.Error
                    width: 160
                    height: 100
                    source: group.picture
                    sourceSize: Qt.size(320, 200)
                    fillMode: Image.PreserveAspectFit
                    horizontalAlignment: Image.AlignLeft
                    asynchronous: true
                    cache: false
                }

                Repeater {
                    model: KeyedRows {
                        objectProp: "path"
                        rows: group.modelData.files
                    }

                    ToggleRow {
                        required property var modelData

                        disabled: !root.same.mayGo(group.modelData, modelData.path)
                        text: root.same.words.shown(modelData.name)
                        subtext: root.same.about(modelData)
                        checked: root.same.ticked.includes(modelData.path)
                        onToggled: root.same.tick(group.modelData, modelData.path, checked)
                    }
                }
            }
        }
    }
}
