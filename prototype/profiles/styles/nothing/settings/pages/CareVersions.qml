// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

// One file or folder at different times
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
    readonly property var file: root.care?.file ?? null

    Column {
        width: parent.width

        Text {
            x: 18
            width: parent.width - 36
            text: root.file?.path.split("/").pop() ?? ""
            textFormat: Text.PlainText
            elide: Text.ElideMiddle
            color: root.kit?.fg ?? "#f2f2f2"
            font {
                family: root.kit?.dotFont ?? "Doto"
                pixelSize: 40
                weight: Font.Black
                variableAxes: ({ "ROND": 100, "wght": 900 })
            }
        }
        Words {
            kit: root.kit
            text: root.file?.path ?? ""
        }
        Words {
            kit: root.kit
            text: root.care?.searching ? root.tr("One moment...") : root.care?.restored ? root.tr("Brought back: %1").arg(root.care.restored) : root.file?.versions?.length === 0 && !root.care?.error ? root.tr("No copy has it. It was made after the last backup, or it is left out.") : ""
        }
        Words {
            kit: root.kit
            bad: true
            text: root.care?.error ?? ""
        }
    }
    Group {
        kit: root.kit
        visible: (root.file?.versions?.length ?? 0) > 0
        title: root.tr("Previous versions")

        Repeater {
            model: root.file?.versions ?? []

            Line {
                id: version

                required property var modelData
                readonly property bool off: Boolean(root.care?.searching)

                kit: root.kit
                icon: root.file.folder ? "folder" : "history"
                title: root.care.when(version.modelData.time)
                sub: [version.modelData.size >= 0 ? root.care.size(version.modelData.size) : "", version.modelData.same ? root.tr("as it is now") : ""].filter(Boolean).join(" · ")
                actions: [
                    { text: root.tr("Open"), off: version.off, run: () => root.care.restore(version.modelData.copy, root.file.path, "look") },
                    { text: root.tr("Copy beside"), off: version.off, run: () => root.care.restore(version.modelData.copy, root.file.path, "beside") },
                    { text: root.tr("Bring back"), off: version.off, run: () => root.care.restore(version.modelData.copy, root.file.path, "here") }
                ]
            }
        }
        Words {
            kit: root.kit
            text: root.tr("Nothing is overwritten: the one of now stays, with \"before\" and the date in its name.")
        }
    }
}
